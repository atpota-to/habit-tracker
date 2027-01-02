# 11 · Port spec: the app shell, Home, the check-in and the flows around it

Scope of this file (the "home-checkin" slice of the native port):

| Web source | What it is | iOS home |
|---|---|---|
| `src/app/*` | root, gate, routes, shell, flow layout, the public layout and its bar (signed out, D-22), nav, overlays, keyboard, theme, sync status, running clock, boot screen and its per-page shapes (`BootPlaces.jsx`), Bluesky composer, overlay host, route errors, focus after navigation (`useRouteFocus.js`, `useFocusClear.js`), page transitions (`pageTransition.js`) | `ios/Tracker/App/` |
| `src/app/effects/*` | toasts, preference sync, level / goal / double-stop watchers, celebration, sign-in and load-error prompts, boot (`PageTransitions.jsx` is View Transitions bookkeeping: not ported) | `ios/Tracker/App/Effects/` |
| `src/state/loadErrorStore.js`, `src/hooks/useLoadRetry.js`, `useRetryFocus.js` | who says a failed first load (one card, or the toast), Try again | `ios/Tracker/App/LoadErrorCenter.swift`, `LoadRetry.swift` (§2.16) |
| `src/screens/home` | Home (D1, D1b, DD1) | `ios/Tracker/Screens/Home/` |
| `src/screens/checkin` | the check-in flow and its summary (D2, D2b, D2c, D3, DD2) | `ios/Tracker/Screens/Checkin/` |
| `src/screens/checkins` | check-in list, one check-in's setup, reminders | `ios/Tracker/Screens/Checkins/` |
| `src/screens/log` | the log sheet (D4b) and the journal composer | `ios/Tracker/Screens/Log/` |
| `src/screens/onboarding` | first run (D0a, D0b) | `ios/Tracker/Screens/Onboarding/` |
| `src/screens/landing` | signed-out landing | `ios/Tracker/Screens/Landing/` |
| `src/screens/auth` | sign in, create an account | `ios/Tracker/Screens/Auth/` |
| `src/screens/accounts`, `src/utils/signInIdentity.js`, `src/utils/accounts.js` (words) | the Accounts sheet, the account face and row, the identity lookup the sign-in shares (P9.1, D-29); `accounts.js` and `signInIdentity.js` are ported by 03 (`AccountList`, `SignInIdentity`, C-196), drawn here | `ios/Tracker/Screens/Accounts/` (§11.3) |
| `src/screens/notfound`, `src/screens/shared` | not found; the tracker glyph (12 owns the rest of `shared/`: `RouteFigure`, `MissingRecord`, `LoadNotice`) | `ios/Tracker/Screens/Shared/` |
| `src/screens/legal`, `src/constants/legal.js` | the privacy policy, terms of use and contact pages (#168: public signed out) | not ported as screens: the web pages in an in-app Safari sheet (§10.3, C-194) |
| hooks used by these | `useHomeModel`, `usePartsState` (02), `usePrivateInputLocks` (08), `useNextCheckin`, `useCheckinFlow`, `useCheckinSetup`, `useReminders`, `useRemindersLive`, `useOneTap`, `useTrackerClock`, `useLogSheetBusy`, `useMinute`, `useAuth`, `useSignedOut`, `useDocumentTitle` (`useHeadingTitle`), `useLoadRetry`, `useRetryFocus`, `useAppUpdater`, `useBoot`, `useStateToast`, `useHomeFriends`, `useFriendsAppView`, `useJoinedChallenge` (Home's rail and the summary's race row; `useHomeChallenges` now serves only Friends' groups, 13), `useChallengeBoard`, `useChallengeRecord`, `useYouBack`, `useBskyCompose`, `useProfileDraft`, `useReferralInvite`, `useImageDrafts`, `useJournalPhotos`, `useActorSearch`, `useAvatarUrl`, `useLeveling`, `useRecordUri`, … (`useNumberEntry` and `useArmedClock` exist in `src/hooks/` but nothing in the app imports them: dead code, no port needed) | view models in the app target; the pure logic in TrackerKit (§16) |
| `src/screens/library` (P10, D-31) | the Books and Films sheets: 14 owns them (14 §2.11, §7 to §9); this file opens them from the overlay host (§2.8) and Home's one tap (§3.5) | 14's files |
| `src/ui/ScrollFoot.jsx`, `src/ui/scrollEdges.js` (#176) | the scroll edges: 10 §6.5 owns them; this file says which of its screens wear them (§2.5, §2.12, §2.15, §5, §7.1, §9, §10.1) | 10's `DesignSystem/` |

This file follows the web at `7ad3c23` (main is `d56a583`, which is
`7ad3c23` plus #179, 09's GPX scanner, a change none of this file's web
files take: 00's Web baseline). #177 (P9.2 and P9.3,
D-30, pace toward a goal) reaches these screens as: a checkpoint reached
toasts (§2.11); Home's rows and the challenge card say the pace (§3.5,
§3.8); the check-in's card and the summary's answer rows say it (§4.4,
§5). #176 (P10, D-31, Books and films, and the scroll edges) reaches them
as: the library sheet in the overlay host (§2.8), Home's one tap for a
Books or Films tracker (§3.5), the scroll edges on the shell's and the
flows' foots (10 §6.5), and the legal pages' new words (§10.3). The pure
pace rules are 04's `GoalPace` (04 §2.21, §3.12); the challenge's pace
words are 06's (06 §2.25).

Read with: `docs/design/spec.md` (binding), `architecture.md`, `data-map.md`
(§2.2 logging calls, §2.7 check-ins, §2.8 clock, §5 gate and effects, §6.1–6.4,
§6.13–6.15; §5.2, §5.6 and §5.7 for the gate, the routes and the signed-out
public pages), `decisions.md` (D-1, D-2, D-11, D-15, D-17, D-19, D-21 and
D-22 matter most here), spec §10.5 (the states) and §8 (accessibility),
`src/ui/README.md` (the primitives these screens are built from; the
DesignSystem port spec covers them) and the artboards D0a, D0b, D1, D1b, D2,
D2b, D2c, D3, D4b, DD1, DD2 in `docs/design/artboards/png/`.

Conventions in this file:

- **Strings in `code font` or “quotes” are normative copy.** Keep the curly
  apostrophe `’` where the web has it. No em dashes, no exclamation marks
  (spec §7). `{name}` marks an interpolation.
- "Phone" means iPhone, and an iPad in compact width (Slide Over, narrow
  Split View). "iPad" means regular horizontal size class, the port of the
  web's ≥1000px desktop layout (sidebar, rails, inspector, three-column
  check-in). Decide by `horizontalSizeClass`, never by device idiom, so iPad
  multitasking behaves.
- "Store" is TrackerKit's `@MainActor @Observable TrackerStore`; store
  actions keep the web names in lowerCamelCase (`logNumber`, `editDay`,
  `startOccurrence`, …). Every write is optimistic and offline-first (the
  outbox), exactly as data-map §2 says, unless marked NET.
- A11y notes translate the web's ARIA to SwiftUI: `role="status"` →
  `AccessibilityNotification.Announcement`; `aria-current` →
  `.accessibilityAddTraits(.isSelected)`; `aria-pressed` → `.isToggle` +
  `.isSelected`; `role="radiogroup"` → an `accessibilityRepresentation` of a
  `Picker` or `.accessibilityElement(children: .contain)` with
  `.isSelected` on the chosen radio; headings → `.accessibilityAddTraits(.isHeader)`
  (or `.accessibilityHeading(.h1/.h2)`); 44 pt minimum targets via
  `.frame(minWidth: 44, minHeight: 44)` + `.contentShape(Rectangle())`.
- Every screen must work at Dynamic Type up to AX5 (stack horizontally laid
  rows vertically past `.accessibility1`, use `ViewThatFits`), in light and
  dark, and with Reduce Motion (the 220 ms card slide becomes a 120 ms fade;
  the 240 ms sheet rise is the system's).

---

## 1. Native architecture for this slice

### 1.1 Files (app target)

```
ios/Tracker/
  App/
    TrackerApp.swift            @main; WindowGroup → AppRootView; onOpenURL; scenePhase; BG refresh
    AppRootView.swift           the gate (§2.1) + the always-mounted hosts (toasts, overlays, effects)
    AppRouter.swift             @Observable: selected tab, one NavigationPath per tab, presented flow,
                                open*() movers callable from any code (was nav.js movers + RouterBridge)
    AppRoute.swift              enum AppRoute + enum FlowRoute; DeepLink → (tab, [AppRoute], FlowRoute?)
    RecordRoute.swift           a record permalink's view: RecordUriState (§2.2) + recordTarget (port of RecordRoute.jsx)
    AppShell.swift              the one shell: AppSidebar beside the places where the window is wide (§2.3, C-14)
    PlaceTabs.swift             TabView (4 tabs and the plus, C-335, each a NavigationStack) + running-clock accessory; its bar put away beside the sidebar
    KeptPlaces.swift            where the app was, for when the system ends it while it is away (§2.8)
    AppSidebar.swift            brand · 4 places · New tracker · next check-in · account · sync
    ScreenScaffold.swift        TabRootHeader / SubPageHeader (port of Screen.jsx Page/ScreenHeader)
    FocusScreen.swift           flow container + FocusBar (port of FocusLayout.jsx)
    PublicLayout.swift          signed-out frame for a public page (port of PublicLayout.jsx, §2.15)
    PublicBar.swift             Create an account + Sign in (port of PublicBar.jsx, §2.15)
    SignedOut.swift             EnvironmentValues.isSignedOut (port of useSignedOut, §2.15)
    LoadErrorCenter.swift       one failed-first-load card at a time (port of loadErrorStore.js, §2.16)
    LoadRetry.swift             Try again on a "didn't load" card (port of useLoadRetry + useRetryFocus, §2.16)
    RouteFocus.swift            Back returns VoiceOver focus to the opener (port of useRouteFocus, §2.17)
    SyncStatusView.swift
    RunningClockStrip.swift
    BootView.swift              the boot screen: offline, neutral, flow, summary, first-run shapes
    BootSplash.swift            the splash: the mark in motion while nobody is known (§2.1a)
    BootPlaces.swift            each page's loading shape (port of BootPlaces.jsx, §2.1)
    ScreenErrorView.swift       "Something went wrong" (§2.14)
    Overlays/
      OverlayCenter.swift       @Observable open/held queue (port of overlays.js)
      OverlayHost.swift         .sheet(item:) for log, compose, report, import (12's ImportSheet), accounts (§11.3),
                                library (14's LibrarySheet, P10)
      ComposerSheet.swift       + ComposerModel.swift (port of Composer.jsx + useBskyCompose)
    Toasts/
      ToastHost.swift           draws TrackerKit.ToastCenter
      StateToast.swift          the "stands for a state" toast helper (useStateToast)
    Effects/
      AppEffects.swift          boot, foreground resync, notifications refresh, preferences sync
      LevelWatcher.swift  GoalWatcher.swift  ReconcileTimerWatcher.swift
      CelebrationEffect.swift  SignInPrompt.swift  LoadErrorPrompt.swift
    Keyboard/
      ShortcutLayer.swift       hardware-keyboard shortcuts (§2.12)
    ThemeController.swift       System / Light / Dark (§2.13)
    SafariSheet.swift           SFSafariViewController in a sheet: the legal pages (§10.3)
  Screens/
    Home/        HomeView, HomeHeader, HomeEmptyStates, HomeCheckinsSection, CatchUpCard,
                 HomeTodaySections, HomeFriends, HomeChallengeCard, WeekLedgerCard, HomeViewModel
    Checkin/     CheckinFlowView, CheckinNotAskingView, CheckinCardInput (+ one file per kind),
                 WorkoutFormView, CheckinContextColumn, NoteSheet, CheckinSummaryView, CheckinSession
    Checkins/    CheckinsListView, PauseAllSection, CheckinSetupView (+ sections), RemindersSection
    Log/         LogSheet, LogTrackerPicker, LogWords (§8.1a), LogBodies, WorkoutLogBody, JournalBody, JournalPhotos
    Onboarding/  FirstRunView, IdeasStepView, ProfileStepView, SetupStepView, FirstRunModel
    Landing/     LandingView, LandingSampleTile, FeaturesView (§10.1b), LandingWordList, DataLevelsView, LegalLinks   (SampleMoodCard is gone: §10)
    Auth/        AuthFrame, BrandMark, SignInView, CreateAccountView, HandleField
    Terms/       AcceptTermsView   (§2.19)
    Accounts/    AccountsSheet, AccountFace (the face and AccountRow), IdentityLookup   (§11.3, P9.1)
    Shared/      TrackerGlyph, NotFoundView
```

Primitives used below (`CheckinHero`, `CheckinCatchUp`, `CheckinCard`,
`RatingInput`, `AmountInput`, `CountInput`, `YesNoInput`, `NoteInput`,
`ClockFace`, `RepeatForm`, `UndoStrip`, `Progress`, `FocusBar`,
`CheckinQueue`, `CheckinPanel`, `TrackerRow`, `ListRow`, `RowIcon`, `Card`,
`Section`, `Ledger`, `Standings`, `PrivacyNote`, `Empty`, `Skeleton`,
`DayPicker`, `PickGroup`, `ChoiceCard`, `ChipToggle`, `Checkbox`, `Stepper`,
`Segmented`, `Field`, `Toast`, `MiniLine`, `MiniBars`, `Tile`, `Board`,
`TabBar`/`Sidebar`) live in `ios/Tracker/DesignSystem/` and are specified in
the DesignSystem port file; this file only says how the screens use them.

### 1.2 Navigation model

- `AppRouter` (`@MainActor @Observable`, app target) owns:
  `selectedTab: Place` (`.home, .trackers, .friends, .you`),
  `paths: [Place: NavigationPath]`, `flow: FlowRoute?` (presented as a
  `fullScreenCover` on phone and iPad: the check-in, its summary, New
  tracker, new challenge, new group), and `overlay` hand-off to
  `OverlayCenter`.
- `AppRoute: Hashable` cases used by this slice: `.checkins`,
  `.checkinSetup(id: String)` (`"new"` creates), `.tracker(uri:, suffix:)`,
  `.trackerSettings(uri:, section:)`, `.profile(actor:, tab:)`, `.activity(did:, rkey:)`,
  `.challenge(uri:)`, `.area(uri:)` (a public folder's permalink, any
  repo's; 12 draws your own as its area's page and sends someone else's on
  to their profile), `.notifications`, `.achievements`, `.leaderboard`,
  `.settings`, `.notFound(path:)`. Other files add their own. The legal
  pages are no route: `/privacy`, `/terms` and `/contact` open the in-app
  Safari sheet (§10.3).
- `FlowRoute` cases: `.checkin(id:, start: CheckinStart)` where
  `CheckinStart` carries the web's `location.state` (`rkey`, `card`, `from:
  .summary`, `undo: UndoPlan`); `.checkinDone(id:, rkey:, last: CarriedUndo?)`;
  `.newTracker(step:)`; `.newChallenge(hint:)`; `.newGroup`. The check-in and
  its summary are **one** cover whose content switches (the web replaces the
  route, `replace: true`), so Done/Leave dismiss the cover and nothing is
  left on a stack.
- The movers keep the web names so the store and other files can call them
  without UI imports: `openHome()`, `openTrackers()`, `openBoard()`,
  `openCreate()`, `openFriends()`, `openGroups()`, `openYou()`,
  `openCheckins()`, `openCheckinSetup(id = "new")`, `openCheckin(id,
  replace:)`, `openCheckinDone(id)`, `openTracker(uri, suffix:)`,
  `openTrackerSettings(uri, section:, addCheckpoint:)`,
  `openProfile(did, tab:, hint:)`, `openActivity(…)`, `openChallenge(uri)`,
  `openNotifications()`,
  `openAchievements()`, `openLeaderboard()`, `openSettings()`,
  `openSpaces()`, `openInvites()`, `openEditProfile()`,
  `openBlockedAccounts()`, `goBack(fallback:)`, plus `openNewChallenge()`
  (`/friends/groups/new`), `openNewGroup()` (`/friends/groups/new-group`),
  `openTrackerHistory(uri)` (`…/history`) and the legacy aliases the web
  keeps (`openDetail` = `openTracker`, `openHistory` = `openTrackerHistory`,
  `openChallengeDetail` = `openChallenge`, `openUserProfile(did, actor, tab)`
  = `openProfile(did, tab:, hint: actor)`, `closeSheet` = `goBack`).
  `openArea(_ folderOrUri:, replace: false)` (nav.js, P8.4) pushes
  `.area(uri:)` for a folder record or its at:// URI in a public repo
  (08's `areaPath`, `areas.js`: any public folder, yours or someone else's,
  whose page 12 then opens or sends on to their profile), and anything else
  (a folder in a space, a tracker's URI, nil) opens Trackers grouped by area
  (`AREAS_PATH`, `/trackers?group=folder`) instead, so it always lands
  somewhere (a group's descriptor folder passed as a record is never an
  area: `areaPath` is nil for it).
  Vectors (check-shell at `ddecb23`): an at:// folder URI → its permalink,
  `replace` false · a folder record with `replace: true` → the same, replaced
  · a space folder, a tracker's URI, nil → `/trackers?group=folder` · before
  the router exists → `false`. Four
  hand-offs that are not routes: `openImportSheet(trackerUri)`
  (overlays.js, P8.6) opens the `.import` overlay (§2.8),
  `openAccounts(intent: AccountsIntent? = nil)` (overlays.js, P9.1) opens
  the `.accounts` overlay (§2.8, §11.3; `.add` opens on Add an account,
  which nothing passes yet),
  `openLibrarySheet(_ trackerUri: String, uri: String? = nil, film:
  FilmWork? = nil)` (overlays.js, P10) opens the `.library` overlay
  (§2.8; 14 draws it), and
  `openLegal(_ page: LegalPage)` presents the Safari sheet (§10.3).
  `openCheckinDone` replaces by default (`replace: true`); `openProfile`'s
  `hint` (`{ handle, displayName, avatar }`) and `openActivity`'s `item` ride
  along so the header paints at once. `openTracker(uri, replace:, suffix:,
  madeToast: Int? = nil)` carries the "made" toast's id (New tracker,
  Duplicate, Track this too; the web's `madeState(toast)` in the
  navigation's state) as a one-shot `RouteHints` entry keyed by the URI, so
  the tracker's page can take that toast down if it then says the tracker
  wasn't saved (12 §1.2). `openTrackerSettings(_ uri: String, section:
  TrackerSettingsSection? = nil, addCheckpoint: Bool = false)` carries the
  tracker page's `Add` and `Add a checkpoint` (P9.2, D-30; 12 §7.14; the
  web's link to `…/edit/goal?add=checkpoint`, `TrackerBody.jsx#GoalPlan`):
  with `addCheckpoint` and `section == .goal` it inserts the route's `uri`
  into `RouteHints.addCheckpoint` (a `Set<String>`) as it pushes
  `.trackerSettings(uri:, section: .goal)`; with another section, or
  before the router exists, it sets nothing (the web reads `add` only on
  the Goal section, `TrackerSettings.jsx`). The settings view takes it
  once as it appears, `hints.addCheckpoint.remove(uri) != nil`, only for
  `section == .goal`, and hands it to the Goal section, which adds one
  checkpoint as the form opens and never another (12 §10.1; the web's
  `addUsed`, threaded through `Sections.jsx#GoalSection` and
  `GoalFields.jsx` to `GoalPlanFields.jsx`'s `addOnOpen`). A received
  `…/edit/goal?add=checkpoint` inserts the same seed as it builds the
  settings stack (§1.3). The request is
  never part of the route, so a restored route adds none. Every mover
  returns `false` before the router exists (web `go()`), so a store
  callback at launch is a no-op. A
  mover sets the tab that
  `tabForPath` (TrackerKit) names for the destination, then appends to that
  tab's path, so an opened tracker lands under Trackers and someone else's
  profile under Friends.
- **The back rule** (nav.js): back pops when the app pushed the page
  (`isPushed(location)`: the history key isn't `'default'` and the location
  doesn't carry `state.firstOfVisit`); a page opened cold from a link
  replaces itself with its parent, and that replace carries
  `FIRST_OF_VISIT` (`{ firstOfVisit: true }`), so the parent is still the
  visit's first page and its own Back follows the same rule instead of
  leaving the app. Natively: a deep link builds the full stack
  (`[parent, page]`), so the system back button always leads into the app,
  never out, and the stack's root is the visit's first page by
  construction; nothing ports `isPushed` or `FIRST_OF_VISIT`. No custom back
  links: use the system navigation bar's back button, whose title is the
  parent's title ("You", "Check-ins", "Trackers"), which matches the web's
  "‹ You". A page reached from both You and Settings (Check-ins, Blocked
  accounts, …: `hooks/useYouBack.js`) names whichever pushed it, which the
  system back title already does. Since 2027-01-01 the web's pages under
  You also go back to Home when Home's page opened them (the bell, `Check-ins
  are paused`), say `Back` alone when pushed from a page they can't name,
  and stay in Home, its tab lit, until that Back (`nav.js#placeOf`; web spec
  §10.51). Not carried: here the mover still sets the You tab and pushes on
  its stack (00, I-145).

### 1.3 Deep links and universal links

`TrackerApp.onOpenURL` and `.onContinueUserActivity(NSUserActivityTypeBrowsingWeb)`
parse with TrackerKit `RouteParser` (port of `nav.js#recordTarget`,
`tabForPath`, `utils/permalinks.js#parseRecordRoute`). Every web route in §2.2
resolves. Order for every URL the app receives (a universal link, a user
activity): first 03's `CallbackQuery.stripped(_:)` (`Net/BFF/CallbackQuery.swift`)
takes `session`, `did`, `signin` and `error` off it; then `?ref=` is captured
(TrackerKit `ReferralService.captureRef`), before the session check, exactly
as `main.jsx` does; a share link `/s?…` is turned into its in-app
destination by 06's `AppLinks.shareDestination(query:)`
(`Util/Social/Share/OG.swift`: same origin only, the same four params
dropped, `ref` captured first); only then does `RouteParser` see it. A notification tap
(reminder) carries `/check-in/{id}` in `userInfo["url"]` (C-12) and goes
through the same parser. Unknown paths open `NotFoundView` (§12).

A received `…/edit/goal` link whose query's `add` is `checkpoint` (its
first `add` item, as the web's `URLSearchParams.get('add')`) builds the
settings stack as any settings link does and inserts the route's `uri`
into `RouteHints.addCheckpoint` (§1.2), so the Goal section opens with one
checkpoint added, as `TrackerSettings.jsx` does for `?add=checkpoint`;
the query is not kept in the route. Another `add` value, or the query on
`…/edit` or another section, sets nothing. The sign-in's `returnTo`
(§11.1) keeps the query (`returnPathFor` drops only the trip's own
items), so a link opened signed out adds the checkpoint once signed in.

The app never reads `session`, `did`, `signin` or `error` from a URL it
receives (a universal link, `onContinueUserActivity`, a notification): only
the `ASWebAuthenticationSession` completion hands it a callback URL (03 owns
sign-in; the app registers no URL type, C-15). `CallbackQuery.stripped`
removes them from any received URL before routing, as the web strips its
`CALLBACK_PARAMS`, and `returnPathFor` (§11) drops them with `ref` from a
path it keeps.
Signed out, a received link is routed by `GatePhase.signedOutView` (§2.15):
until universal links exist (I-7) the only signed-out screens are the
landing, Create an account and Sign in.

A crafted address never reaches the wrong screen or crashes routing
(`nav.js` and `utils/permalinks.js#decodeSeg`): a path segment that doesn't
percent-decode (`%E0%A4%A`; Swift's `removingPercentEncoding` returns nil
for it) names no record and no person, an empty segment inside the path
(`/profile//x`, `//profile/x`) matches no route, and `/profile/edit` is the
profile editor in any case and escape (`/profile/Edit`, `/profile/%45dit`).

---

## 2. The app shell (`src/app`)

### 2.1 The gate (`AppRoot.jsx`, `gate.js`, `BootScreen.jsx`)

TrackerKit `GatePhase.of(auth:, store:, sync:, onboardingOpen:)` is a straight
port of `gate.js#gatePhase` and `awaitingFirstLoad`:

```
if !auth.isReady                                  → .booting
if deletion.isDone                                → .deleted     // Delete account's done page (13 §12.12)
if deletion.isStuck                               → .deleting    // this device's part is held, session or not
if !auth.isAuthenticated                          → .signedOut
if deletion.isUnderWay                            → .deleting    // the account in use has a flag
if Terms.isDue(auth.termsAccepted)                → .terms       // accepting the terms (§2.19)
if store.status is .idle or .loading              → .booting
if onboardingOpen || needsOnboarding(store, sync) → .onboarding
if awaitingFirstLoad(auth, store, sync)           → .booting
else                                              → .ready
```

`needsOnboarding` = status ready, `loadedAt` set (a complete online load this
session), online, and `looksFirstRun` (no `preferences.onboardedAt`, no
trackers, no folders). `awaitingFirstLoad` = status ready, no `loadedAt` and
no `settledAt`, online, backend reachable, and `looksFirstRun`: an empty
snapshot waits on the boot screen until the first load says which it is, so
Home never paints and then gets pulled into first run under a tap.

`auth.isReady` comes with the session check's answer, or before it: a launch of an
account whose saved session, terms and copy leave nothing for the answer to change
about the page opens on them at once (`LaunchAhead`; 03 §2.2 "Opening ahead", 00
C-332). The answer then takes the page away only from an account that was deleted
elsewhere: terms that have come due wait for the next launch, and a session that is over
keeps the page, with the sign-in asked for over it. The sync words stay those of an app
that is online until the check says otherwise (`auth.offline`).

`AppRootView` body, in order (everything above the gate is always mounted,
data-map §5.2 fix 1):

1. `ToastHost` overlay (top of the z-stack, above sheets: attach it to the
   window with an overlay `UIWindow` or `.overlay` on the root plus a
   `.presentationBackgroundInteraction` aware sheet host, so toasts show over
   an open sheet, which the web does by leaving the toast region out of the
   inert sweep).
2. `OverlayHost` (§2.8).
3. `AppEffects` (§2.11): boot calls, foreground resync, preferences sync,
   level/goal/double-stop watchers, celebration, sign-in prompt, load-error
   prompt, reminders sync.
4. The phase view (`AppRoot.jsx#Gate`). `path` is the address the app was
   opened at (a universal link, a reminder's `/check-in/{id}`), else `/`:

| Phase | View |
|---|---|
| `.booting`, a flow's address (`RouteParser.flowOf(path) != nil`), `GatePhase.flowBootShape(…) == .flow` (the session resolved, or `hadSession()`, and not offline) | the flow's own boot inside `FocusScreen`, never inside the tabs: `BootView(shape: .checkin / .summary / .form)` |
| `.booting`, a flow's address, `flowBootShape == .neutral` (nobody known yet: the sign-in may be next) | the splash (§2.1a) over a bare `BootView(shape: .neutral)` |
| `.booting`, any other address, `GatePhase.bootChrome(…) == .shell` | the shell (`AppShell`) around `BootView()` in the address's shape (`GatePhase.bootShape(path:)`), tabs inert, no running clock, unread badge 0 |
| `.booting`, `bootChrome == .side` (someone signed in, first run not known to be done; 00 C-308) | `BootingShell(shape:, hasTabs: false)`: where the layout has a sidebar, the sidebar beside `BootView` in the address's shape, so the page doesn't move by the sidebar's width when the app lands; on a phone `BootView` alone, as `.bare`, so the tabs never flash before first run |
| `.booting`, `bootChrome == .bare` | the device is offline with nothing to show: bare `BootView(offline: true)`. Otherwise nobody is known to be signed in: the splash (§2.1a) over a bare `BootView(shape: .neutral)` |
| `.signedOut` | by `GatePhase.signedOutView(path)` (§2.15): `.landing` → `LandingView`; `.createAccount` → `CreateAccountView`; `.publicPage` → `PublicLayout` around the route's own screen, read only; `.signIn` → `SignInView`, which opens on Welcome back when this device has accounts (§11.1) and returns to `path` after sign-in. All in one signed-out `NavigationStack` |
| `.deleting`, `.deleted` | `DeletingAccountView` alone, for any address (13 §12.12; `docs/design/account-deletion.md` §3.3) |
| `.terms` | `AcceptTermsView` alone, for any address (§2.19); where the person was going is kept for after it |
| `.onboarding` | `FirstRunView()` as the whole window (it is not a sheet; it replaces the shell); while it builds, `BootView(shape: .firstRun)` |
| `.ready` | `AppShell`: the tab bar where the window is narrow or low, the sidebar where it is wide and tall |

The rows that boot are decided in one place, TrackerKit's
`GatePhase.bootScreen(…) -> BootScreen` (`splash`, `shell`, `side`, `flow`,
`offline`), from `bootChrome` and `flowBootShape` below.

The web also holds `.booting` while its launch update gate asks for a new
build and installs it behind the boot screen (`utils/updateGate.js`, #164,
with the words `Updating the app`), and lets the app in from behind it with a
reveal (#172). The App Store updates a native app, so the port has no such
hold and none of its words: not ported are `drawnPhase`, `useBootReveal`,
`canTransition`, `screenAtPath`, `whenScreenReady`, `wantsUpdateReveal`,
`REVEAL_KEY`, `CARRY_MS` and `html[data-reveal]`. What is ported is the
crossfade itself (`viewTransitions.js#revealTransition`, `--dur-reveal`,
480 ms: 10 §5.5), for the one other thing the web draws with it, the splash
giving way (§2.1a). Any other boot view is replaced by the phase's view at
once, as on the web.

**An account change** (P9.1, D-29; 03 §2.2a: a switch is an in-process store
swap, not a reload, the same stores rebound by 03's
`SignOutCoordinator.switchStores(to:)`, 02 §3.10). When the active DID
changes (a switch from Welcome back or the Accounts sheet, a sign-in that
adds an account, a sign-out that carries on as the next account), the
shell starts over as the web's reload does, at its row of 02's
account-change hub (02 §3.10, C-129: row 2, `leaving` with
`.switched` or `.signedOut`, after the intent inbox has drained as the
account left): `closeAllOverlays()` (§2.8) drops every
overlay, open and held (so a held composer request never posts as the next
account), the flow cover is dismissed, every tab's path is emptied, the
selected tab is Home, `RouteHints`, `RouteFocus` and the toasts are cleared,
and the gate reads `GatePhase.of` for the new store (`.booting` until its
snapshot is in, then `.ready` or `.onboarding`, never the old account's
screen). The effects that hold a per-account baseline start over (§2.11),
and the reminders (§7.4) and the running clock's Live Activity (§2.7)
follow the account you're in through their own rows of the hub. The sign-in's switch (a Welcome back row, or
`Continue` at Is this you?, §11.1) passes its return address (`to:
returnTo`), so a deep link survives the switch; everything else lands on
Home. A sign-out with no next account goes to `.signedOut` (the landing), as
before. No reveal and no transition: the new account's first screen is drawn
at once.

Unsaved changes first (I-79, its default (b)): before a switch, a trip
to a host or a sign-out runs (the Accounts sheet's, §11.3, and 13 §12.10's
Sign out), `AppRouter` asks each tab's top screen `canLeave()`. A
screen with unsaved changes (12 §10.11's tracker settings, alive in its tab
behind the Accounts row) gets its tab selected, the sheet handing off as it
does to its `ConfirmSheet`, and runs its own leave question: `Keep editing`
stops the change, `Discard` or a Save lets it go on. This is the web's
`beforeunload`, which asks before the reload a switch is there. The check-in
setup (§7.1) asks already on a tab switch, so it is never left unsaved
behind the Accounts row.

`GatePhase` additions (TrackerKit `Util/Shell/GatePhase.swift`, exact ports
of `gate.js`):

```swift
public enum BootChrome: Sendable, Equatable { case shell, side, bare }
public enum FlowBootShape: Sendable, Equatable { case flow, neutral }
extension GatePhase {
    /// gate.js#bootChrome: auth not ready → hadSession ? .shell : signingIn ? .side : .bare;
    /// the store idle (the render between the session's answer and the load starting)
    /// → hadSession ? .shell : .side; offline → .bare; else .shell only when
    /// store.preferences?.value.onboardedAt != nil, .side until then
    /// (the load publishes the preferences record as soon as its read lands, 02).
    public static func bootChrome(authReady: Bool, storeIdle: Bool = false, onboardedAt: String?, offline: Bool,
                                  hadSession: Bool, signingIn: Bool = false) -> BootChrome
    /// gate.js#flowBootShape: nil unless isFlow and not offline; .flow when authReady || hadSession, else .neutral.
    public static func flowBootShape(authReady: Bool, isFlow: Bool, offline: Bool, hadSession: Bool) -> FlowBootShape?
}
```

`offline` is `auth.isReady && sync.online == false`; `storeIdle` is
`store.status == .idle`; `hadSession` is `AuthSession.hadSessionAtLaunch`,
the session hint read once when the session object is made, as the web reads
it once at page load. Vectors (the web's `check-shell.mjs`, "gate ·
bootChrome", and `gate.js` run in Node at `2b1fc737`): resolving, no session
before → `bare`; with one → `shell`; resolving, a sign-in just back → `side`
(with a session before too → `shell`); ready, the store idle → `side` (with a
session before → `shell`; offline changes neither); ready, loading, no
preferences record → `side`; `onboardedAt` empty → `side`; set up → `shell`;
set up, offline → `bare`; no preferences record, offline → `bare`; no
preferences record, a session before → `side`. `flowBootShape`: a flow while
resolving with no session before → `neutral`; with one → `flow`; ready →
`flow`; offline → nil; not a flow → nil.

`.side` is the web's third answer (2026-12-31, P16.1): the sidebar from
1000px and no tab bar under it. Nothing here passes `signingIn`, which on the
web is a sign-in's return read from the address at page load: the app's
sign-in comes back into the running app (00 C-308).

`BootView` (port of `BootScreen.jsx` and `BootPlaces.jsx`): each page's own
loading shape (#161), built from the same DesignSystem views the screen uses
with `Skeleton` blocks where its data goes, so when the account lands the
words fill in and little moves. Port the shapes as native skeletons (the
sizes below are the web's, 1 px = 1 pt), not the CSS:

- **Accessibility.** The skeletons sit in one container,
  `.accessibilityElement(children: .ignore)`, labelled by the status words
  (`Loading your trackers` for the boot screen; a screen's own loading
  label otherwise), announced once shortly after it appears
  (`AccessibilityNotification.Announcement`, the web's `Loading` primitive
  fills its polite status a moment late). A title that needs no data is
  drawn as itself and is the screen's header: Home's date and greeting,
  `Trackers`, `Friends`; elsewhere the header is the status words, hidden.
  Use `.redacted(reason: .placeholder)` over real-shaped placeholder views
  or `Skeleton` (10), with a shimmer that stops under Reduce Motion.
- **The shape** comes from the address: `GatePhase.bootShape(path:) ->
  BootShape` (port of `BootScreen.jsx#shapeOf`), with `.firstRun` and
  `.neutral` passed by callers:

  ```swift
  public enum BootShape: Sendable, Equatable {
      case home, trackers, board, friends, you      // the four places' own pages, and the board
      case checkin, summary, form                    // RouteParser.flowOf
      case profile, record, sub                      // someone's profile and its views; a tracker or a challenge; any other page
      case area                                      // your folder's permalink
      case firstRun, neutral                         // only when passed
  }
  ```

  Rule: the trimmed path `/`, `/trackers`, `/trackers/board`, `/friends`,
  `/profile` → the place; else `flowOf(path)`; else `publicPageOf(path)`:
  `profile` → `.profile`, except a people list (`followers`, `following`:
  `isPeopleTab(profileTab(tab))`) → `.sub`; `challenge`, or `tracker`
  without a trailing `/history` → `.record`; else a folder's permalink
  (`RouteParser.recordKind` of its collection) → `.area`; anything else →
  `.sub`.
  Vectors (node, HEAD, the function run as written): `/` home ·
  `/trackers/` trackers · `/trackers/board` board · `/profile` you ·
  `/check-in/ev` checkin · `/check-in/ev/done` summary · `/trackers/new/goal`
  form · `/profile/mira.test` and `/profile/mira.test/badges` profile ·
  `/profile/mira.test/followers` sub · a tracker's permalink record · its
  `/history` sub · `/challenge/did:plc:a/r1` record · `/activity/did:plc:a/r1`
  sub · `/settings`, `/check-ins`, `/notifications` sub. At `ddecb23`
  (`t1.mjs`): an area's permalink area (sub until 25 December 2026) ·
  `/privacy` sub (`publicPageOf` says `legal`, which
  falls to "anything else"; on iOS no boot shape is drawn for it, §10.3).
- **Home**: the real header (kicker `dateLine(now)`, title
  `greetingFor(now)`, the Log pill 73 pt wide on phone / 150 on iPad and a
  44 pt bell circle as blocks). Phone: the ink hero (`--checkin`, its blocks
  in the hero's chip tone: two head lines, a 172×42 big line, a 130×15 line,
  four 32 pt chips, a 60 pt Start block), a section head and three rows with
  32 pt tiles. iPad: the wide hero (220×52 big line, 330×16 line, a 144×60
  Start block and, with shortcuts on, an 84×12 key hint, six 36 pt chips),
  the week's ledger card (title, action, seven day heads, a group label,
  five rows of a dot and name, seven 32 pt cells with radius 10, a summary)
  and the rail's friends card (two rows with 32 pt tiles).
- **Trackers**: title `Trackers`; phone actions a 44 pt circle and a 96 pt
  pill, iPad a 260×44 search and the two-way switch; phone the List | Board
  switch under the head (List raised); the count and grouping line (iPad a
  166×40 select); two sections (five rows, then two) of tracker rows (a
  36 pt tile, the name and reading lines, a 64 pt one-tap pill).
- **Board**: the same head with Board raised; the selects (iPad 166×40,
  146×40 and a 96×16 line; phone two lines); a section head; tiles (phone
  spans 1, 1, 2, 2, 1, 1; iPad six single tiles), each a name line, a figure
  block (120×34 wide, 76×34) and a caption line.
- **Friends**: title `Friends`. Phone: two 44 pt circles as actions, the
  Following | All | Discover switch (Following raised), the groups strip
  (its head and two group cards), two feed cards (a 40 pt avatar, two
  lines, three 32 pt chips). iPad: the head with a search block and a 44 pt
  circle in the main column, the switch with 84 pt segments, the two feed
  cards; the rail's card with two rows.
- **You**: the header hidden (the status words); the head (60 pt avatar,
  name 170×26 on phone / 240×38 on iPad, the handle line, a 64 pt pill, the
  counts line); on phone the sync words under the head; the level card and
  the badges row; the settings section with 7 rows on phone, 9 on iPad
  (iPad draws settings first, then the level card).
- **Someone's profile**: the header hidden; the back row (a 96×20 block; on
  phone the sync words at its end); the head (76 pt avatar, name, two
  lines, a 134×28 chip and two short lines), Follow (52 pt tall) and a
  48 pt circle, the three-way tabs, tiles (4 on phone, 6 on iPad).
- **A tracker's or a challenge's page** (`.record`): its `SolidHero` in the
  skeleton's neutrals (label `grey`): the back row (on phone with the sync
  words on the glass), the glyph, a 50%-wide name, the figure label, a
  120×48 figure, the note line; then the panel with three rows.
- **An area's page** (`.area`, `AreaBoot`): the back block, a 200×26 title
  block, a 70×13 section title over five tracker rows in one card, in
  Trackers' column.
- **Any other page** (`.sub`): a 72×20 back block, a 200×26 title block, a
  panel with a section head and six rows, in the 680 pt column.
- **A check-in** (`.checkin`): the dark check-in page in `FocusScreen` with
  the exit `Leave` (accessibility `Leave the check-in`), which leaves to
  Home (the web goes back when the app pushed the address, else to its
  parent), and the card's place in `--checkin-raised`, on phone at the card's own
  size and insets (at least 560 pt tall), so it doesn't grow when it lands.
  No title, no progress until the screen lands.
- **A form** (`.form`: New tracker, a new challenge or group): the light
  `FocusScreen` with `Cancel`, which leaves to Trackers (New tracker) or
  Groups and challenges; a 55%-wide 34 pt title block and four rows.
- **The summary** (`.summary`): its light column (max 560 pt): a 150×14 and
  a 240×38 block, three rows without subtitles, and the foot with a full
  width `Done` (Esc too) that goes Home, as the summary's does.
- **First run** (`.firstRun`): first run's column (the panel on iPad) with
  three head lines (80%×32, 55%×32, 85%×14) and eleven 44 pt chips with
  radius 14, widths 82, 68, 62, 80, 62, 106, 92, 64, 74, 74, 92.
- **Neutral**: a plain page holding only the status.
- **`.neutral`** is the page alone, and only ever under the splash, which
  says nothing to VoiceOver: this is what reads `Loading your trackers`.
- **`offline: true`** (signed in, nothing on this device, offline): title
  `You’re offline`, text `Your trackers load as soon as you’re back
  online.`, announced as `You’re offline. Your trackers load as soon as
  you’re back online.`; the sync pill only while changes wait to sync
  (`pending > 0`), since the title already says offline. The reconnect
  resync loads the account and the gate moves on by itself.
- The `ScreenFallback` while a screen loads (`label="Loading"`) has no
  native equivalent (Swift views don't lazy-load); drop it, and with it
  `screens.jsx#preloadScreens` and `screenReady`.

Launch: a plain `LaunchScreen` in `--page` colour (white / `#131218`), with
no mark on it, so the boot view follows seamlessly; the boot view then gives
way to the first screen at once. Where nobody is known, the splash comes up
on that same plain page (§2.1a).

### 2.1a The splash (`ui/splash.js`, `ui/splash.css`; web P7.8, spec §10.5; C-312)

What a launch shows while it finds out who is here, where this device holds no
session: a first launch, or one signed out (`BootScreen.splash`). Signed in,
loading keeps its page's shape (§2.1). `BootSplash`, laid over the gate by
`SplashCover`: the app's mark in motion on its tile, and `Ethogram` under it
(`AppInfo.name`, the button style at the heaviest weight, `--ink`), in the
middle of the page.

- **The drawing** is TrackerKit's `SplashMark`, a port of
  `src/ui/brandMark.js` and `splash.js`, held to them by
  `Fixtures/splash.json` (`ios/Tools/export-trackerkit-data.mjs`): three
  sheets turned about the stack's foot, the front one a grid of days whose
  ticked ones make an E. The tile is 96 pt on a phone and 112 on iPad, on
  `--checkin` with its ring; the paints are the `--brand-*` tokens, the same
  in both themes.
- **The motion** is `SplashMotion.frame(after:still:)`, pure, in seconds from
  when the wait began. Nothing for 0.6 s, so a launch that is over at once
  draws no splash; then it fades in (0.24 s) as the tile settles from 0.88,
  the sheets fan out one after another, and the E's days arrive in reading
  order. From 2.1 s after that a wave runs through the days every 3 s, each
  going and coming back, and the sheets give a little as it sets off.
- **Reduce Motion**: the mark stands finished and only fades in.
- **Giving way.** Still less than half faded in, it is gone at once. Showing,
  it dissolves into what comes next over `Motion.reveal` (0.48 s); at once
  under Reduce Motion.
- It takes no touch and is hidden from VoiceOver: the boot view under it says
  `Loading your trackers`. The web's line under the name says `Updating the
  app` and nothing else, so the app keeps its room and no words.

### 2.2 Routes (`routes.jsx`, `screens.jsx`, `RecordRoute.jsx`, `nav.js`)

| Web path | Web screen | iOS destination |
|---|---|---|
| `/` | Home | Home tab root |
| `/check-ins` | Checkins | `AppRoute.checkins` (You tab) |
| `/check-ins/:id` (`new`) | CheckinSetup | `AppRoute.checkinSetup(id)` (You tab) |
| `/check-in/:id` | Checkin (FocusLayout) | `FlowRoute.checkin` cover |
| `/check-in/:id/done` | CheckinDone | `FlowRoute.checkinDone` cover |
| `/trackers`, `/trackers/board` | Trackers, Board | Trackers tab root (other file) |
| `/trackers/new/*` | NewTracker | `FlowRoute.newTracker` cover (other file) |
| `/friends`, `/friends/groups` | Friends, Groups | Friends tab (other file) |
| `/friends/groups/new`, `/friends/groups/new-group` | NewChallenge, NewGroup | covers (other file) |
| `/challenge/:did/:rkey` | Challenge | Friends tab (other file) |
| `/activity/:did/:rkey` | Activity | Friends tab (other file) |
| `/profile` | You | You tab root (other file) |
| `/profile/edit` | EditProfile | You tab (other file) |
| `/profile/:actor`, `/profile/:actor/:tab` | Profile | Friends tab, or You when `:actor` is you (`isMe` by DID or handle) |
| `/profile/:actor/:nsid/:rkey[/…]` and `/space/:authority/:type/:skey/:did/:nsid/:rkey[/…]` | RecordRoute | `RouteParser.recordTarget`: a tracker → `.tracker(uri, suffix: nil/history/log)`; `…/edit[/:section]` → `.trackerSettings`; a challenge → `.challenge`; an entry → `.activity`; a folder in a public repo, with no suffix → `.area(uri)` (12 draws your own as its area's page and opens someone else's profile in its place; P8.4); a folder under `/space/…` or with any suffix → `.notFound`; anything else → `.notFound`. `…/log` opens the tracker page **and** the log sheet over it. |
| `/settings`, `/settings/blocked`, `/settings/spaces`, `/settings/invites`, `/notifications`, `/achievements`, `/leaderboard` | You's sub-pages | You tab (other file) |
| `/privacy`, `/terms`, `/contact` (any case, a trailing slash, any query) | Privacy, Terms, Contact (`screens/legal/`, #168) | not a route: the Safari sheet over whatever is showing, the web page at `AppConfig.privacyPolicyURL`, `termsURL` or `{webAppURL}/contact` (§10.3) |
| `/feed`, `/feed/*` | redirect | Friends |
| `/challenges`, `/challenges/*` | redirect | Friends › Groups |
| `/challenges/new` | redirect | new challenge cover |
| `/insights`, `/insights/*` | redirect | Trackers › Board |
| `/folder/*` | redirect | Trackers (the area pages live at the folder's permalink; this old path still lands on the list) |
| `/log`, `/log/*`, `/quick-log`, `/quick-log/*`, `/record` | redirect | Home |
| `/sign-in`, `/create-account` while signed in | redirect | Home |
| anything else | NotFound | `.notFound(path)` |

`tabForPath(path, me:)` (TrackerKit, exact port; `me` is `RouteParser.Me {
did: String?, handle: String? }`, the web's DID-or-`{ did, handle }`)
decides the tab for a deep link and the sidebar's current item: `/` home; `/trackers…` trackers except
`/trackers/new…` (a flow, nil); `/check-in…` nil; `/friends`, `/challenge`,
`/activity` friends; `/check-ins`, `/settings`, `/notifications`,
`/achievements`, `/leaderboard` you; `/space/…` friends for a challenge or
entry, else trackers when it is yours (or when no DID is known, or the path
doesn't parse), friends when another member's;
`/profile` and `/profile/edit` you; `/profile/:actor` and
`/profile/:actor/:tab` you when it is you (`isMe`: the DID, or the handle
compared lower-cased with a leading `@` stripped), else friends; a tracker or
folder under `/profile/:actor/…` trackers when yours or when no DID is known,
else friends (a folder is an area's page, P8.4: yours under Trackers); a
challenge or entry friends; any other collection nil; an
unknown first segment nil (`/privacy`, `/terms` and `/contact` among them:
the legal pages belong to no tab); `/profile/:actor` whose actor doesn't
percent-decode is friends (someone's profile that can't be found), and
`/profile/edit` in any case or escape is you. Leading and trailing slashes
are stripped first (`/trackers/` = `/trackers`). Verified vectors (node at
HEAD, me = `did:plc:me` / `me.test`): `/` home · `/trackers/new/x` nil ·
`/check-in/ev` nil · `/check-ins/x` you · `/profile/@ME.test` you ·
`/profile/other.test` friends · `/profile/me.test/app.ethogram.number/abc`
trackers · the same under `other.test` friends · `/zzz` nil ·
`/profile/%E0%A4%A` friends · `/profile/Edit`, `/profile/%45dit` you ·
`/privacy`, `/terms`, `/contact` nil · `/profile/me.test/app.ethogram.folder/abc`
trackers · the same under `other.test` friends ·
`/space/did:plc:a/app.ethogram.group/x/did:plc:a/app.ethogram.folder/abc`
friends (another member's; web `ddecb23`, the scratch bench `t1.mjs` over
`nav.js` at HEAD).

`RouteParser.flowOf(path) -> FlowKind?` (`nav.js#flowOf`; `.checkin`,
`.summary`, `.form`), the flows FocusLayout draws, read by the gate and
`bootShape` before the route mounts: `/check-in/{id}` (a trailing slash
allowed) checkin · `/check-in/{id}/done` summary · `/trackers/new` and
anything under it form · `/friends/groups/new`, `/friends/groups/new-group`
form · everything else nil (`/check-in/ev/done/x`, `/trackers/newx`,
`/friends/groups`, `/check-ins/ev`: verified with node).

Signed out, `RouteParser.publicPageOf(path)` (§2.15) names the read-only
public screen at an address, mirroring this table and `recordTarget`.
`recordTarget` vectors: `…/number/abc` → tracker (suffix nil) ·
`…/abc/history` · `…/abc/log` → tracker with that suffix · `…/abc/edit/goal`
→ settings, section `goal` · `…/abc/zzz` → not found · `…/entry/abc` →
activity · `…/challenge/abc/x` (a suffix on a challenge) → not found
(unchanged). A folder (P8.4; the web's redirect to `/trackers?group=folder`
is gone): `/profile/me.test/app.ethogram.folder/abc` → area ·
`/profile/other.test/app.ethogram.folder/abc` → area (the screen opens
their profile, 12) · `…folder/abc/edit`, `…/abc/edit/details`,
`…/abc/history`, `…/abc/log`, `…/abc/bogus` → not found · the same folder
under `/space/…` (a personal-space or group-space folder) → not found
(check-shell at `ddecb23` and `t1.mjs`). The rule, verbatim from
`recordTarget`: `kind == folder` → `plain && !rr.space ? .area : .notFound`,
where `plain` is "no suffix".

**`RecordUriState`** (owner 11; port of `hooks/useRecordUri.js#useRecordUriState`
over `useResolvedDid.js#useResolvedActor`, P6.18). The record route hands
every record screen (a tracker and its settings, and an area's page, 12; a
challenge and an activity, 13) the record's at:// URI and why there is none
yet, so a handle
that doesn't resolve is said instead of loading for ever:

```swift
// App/RecordRoute.swift (app): the record permalink's view, the port of RecordRoute.jsx
struct RecordUriState {
    enum Status: Sendable, Equatable { case ready, resolving, missing, offline, failed }
    var uri: String?
    var status: Status
    var retry: @MainActor () -> Void           // asks the lookup again (after .failed)
}
```

- The `/space/…` form: every part is a DID or a key already, so nothing
  resolves: `uri` is the space-form URI (06's `SpaceURI`), `status` `.ready`,
  or `.missing` when a part is absent.
- `/profile/:actor/…`: the actor trimmed, one leading `@` dropped; empty →
  `.missing`; a DID, or a handle already resolved this session (a session
  cache keyed by the lower-cased handle; one lookup in flight is shared by
  every asker) → `.ready` at once; offline → `.offline` (no lookup; it
  resolves once back online, when the lookup runs again); else `.resolving`
  while 03's `IdentityResolver` resolves the handle, then `.ready` with a
  DID, `.missing` when it answered without one or with a "no such handle"
  (the web's `remoteReadFailure(e) == .missing`, 05), `.offline` when the
  device went offline meanwhile, `.failed` when it didn't answer.
- `uri` is `at://{did}/{nsid}/{rkey}` once the DID is known; `status` is
  `.ready` with a URI, `.missing` when the actor resolved but the URI can't
  be built, else the lookup's status.

`.resolving` shows the screen's loading state; `.missing` (`No account has
that handle`, spec §10.5), `.offline` and `.failed` show the screen's
unresolved-link state (12 §7.1, 13's `UnresolvedLink`), `.failed` with Try
again → `retry()`.

Path builders (`trackerPath`, `checkinPath`, `checkinDonePath`,
`checkinSetupPath`, `profilePath`, `activityPath`, `challengePath`, constants
`HOME_PATH` `/`, `TRACKERS_PATH` `/trackers`, `BOARD_PATH`, `NEW_TRACKER_PATH`
`/trackers/new`, `FRIENDS_PATH`, `GROUPS_PATH`, `YOU_PATH` `/profile`,
`CHECKINS_PATH` `/check-ins`, `SETTINGS_PATH`) are ported to TrackerKit
`Paths` because share links, OG URLs and App Intents need the web form.
New at `ddecb23`: `AREAS_PATH` `/trackers?group=folder` (nav.js; where
`openArea` falls back), `areaPath(folderOrUri)` (08 owns it, `areas.js`:
`/profile/{did}/app.ethogram.folder/{rkey}` for a folder in a public
repo, the DID not percent-encoded since it is 06's `recordPathForUri`, as
`trackerPath` is; nil for a space folder, a tracker's URI or nil; vectors
`areaPath("at://did:plc:me/app.ethogram.folder/3kabc")` →
`/profile/did:plc:me/app.ethogram.folder/3kabc`, from `t3.mjs`), and
the three legal paths `PRIVACY_PATH` `/privacy`, `TERMS_PATH` `/terms`,
`CONTACT_PATH` `/contact` (`constants/legal.js`; iOS uses them only to
recognise a received link, §10.3).
Also port `trackerSettingsPath(uri, section)` (`…/edit` or
`…/edit/{section}`), `trackerHistoryPath(uri)`, `NEW_CHALLENGE_PATH`
`/friends/groups/new`, `NEW_GROUP_PATH` `/friends/groups/new-group`,
`SPACES_PATH` `/settings/spaces`, `INVITES_PATH` `/settings/invites`, and
`groupPagePath(uri)` (`/friends/groups?group={encodeURIComponent(uri)}`, or
`/friends/groups` for nil: a group's page is the Groups screen with a query;
`groupPagePath("at://did:plc:a/x")` → `/friends/groups?group=at%3A%2F%2Fdid%3Aplc%3Aa%2Fx`,
verified with node).
`profilePath(actor, tab)`'s `tab` is `check-ins` | `badges` (none is
Trackers) or a people list, `followers` | `following`.
Exact behaviours: `profilePath(nil)` → `/profile`; `activityPath` of an
at-uri in a space keeps its `/space/…` permalink, of anything unparseable →
`/friends`; `challengePath` of an unparseable uri → `/friends/groups`, of a
space uri → its permalink; `trackerPath` of an unparseable uri → `/trackers`.

**Encoding (parity trap):** every segment is encoded with JS
`encodeURIComponent`, which escapes everything except `A–Z a–z 0–9 - _ . ! ~
* ' ( )`, so a DID's colons become `%3A` (`activityPath('did:plc:a', 'r1')` →
`/activity/did%3Aplc%3Aa/r1`, `checkinPath('a b')` → `/check-in/a%20b`).
Foundation's `.urlPathAllowed` keeps `:` and `@` on Apple platforms (and
swift-corelibs-foundation on Linux differs: it escapes `:`), so never rely
on it; define a `jsURIComponent` `CharacterSet` in TrackerKit and use it for
every builder, so links compare equal with the web's and with `tabForPath`'s
string checks. Compiled and run with the Swift 6.4.1 toolchain on Linux; it
matches JS `encodeURIComponent('é@:/?')` = `%C3%A9%40%3A%2F%3F`:

```swift
public let jsURIComponent: CharacterSet = {
    var s = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
    s.insert(charactersIn: "-_.!~*'()")
    return s
}()
public func encodeURIComponent(_ x: String) -> String {
    x.addingPercentEncoding(withAllowedCharacters: jsURIComponent) ?? x
}
```

### 2.3 The shell (`Shell.jsx`)

One view, `AppShell`, holds both layouts (C-14), so a window that changes size
keeps every place's pages.

**Phone (`PlaceTabs`)**: a native `TabView` over `BarItem` (the router's
`selectedTab`, and the plus) with four `Tab`s, each holding a
`NavigationStack(path:)`, and the plus between Trackers and Friends (web D-72,
C-335; its sheet is §2.20):

| Tab | Title | SF Symbol (outline / filled when selected) | Root |
|---|---|---|---|
| `.home` | `Home` | the DesignSystem nav icon (house) | `HomeView` |
| `.trackers` | `Trackers` | grid | `TrackersView` (other file) |
| `.friends` | `Friends` | people | `FriendsView` (other file) |
| `.you` | `You` | person | `YouView` (other file) |

**The plus** is a tab to the system and never the selected one: a disc
(`plus.circle.fill`, 36 pt, a template picture) with no word, named `Log or start
something`. `TabPressGuard` answers a press before the bar moves:
`router.openAddSheet()` (nothing until the gate is `.ready`), then no. A page that
hides the bar hides it too, as on the web, and the iPad's sidebar has none.

- Use the DesignSystem's nav glyphs as template images so the tab bar
  matches D1's icons; tint the selected item `--ink` (the system glass tab
  bar replaces D1's 60×30 `--fill-on` pill: accept this as the native
  idiom; see open questions).
- **Badge on You**: `.badge(unreadCount)` with the web's `badgeText` (`99+`
  above 99); the accessibility label becomes `You, {n} new notification` /
  `You, {n} new notifications` (web `badgeLabel`). While booting the badge is
  0.
- Re-selecting the current tab pops its stack to root (system behaviour) and,
  on Home, scrolls to top.
- A page that brings its own bottom bar (the web's `data-tabbar="off"`: a
  tracker page's "5 km · Log a run" foot) hides the tab bar with
  `.toolbarVisibility(.hidden, for: .tabBar)` on that page.
- The running clock (§2.7) is the tab view's bottom accessory
  (`.tabViewBottomAccessory`, iOS 26+), so it sits just above the tab bar
  under the thumb, as the web's fixed strip does.
- The tab bar's scroll edge (#176, spec §5 "Scroll edges"): the web's tab
  bar fades the page into its top edge (`watchContentOver`, 24px above the
  running clock when one runs) unless a page's own `ScrollFoot` is fading;
  natively the system's scroll edge effect does it under the tab bar and
  its bottom accessory, so the shell draws nothing (10 §6.5). A page whose
  foot replaces the tab bar hides it (above: on a phone a tracker's page
  and a challenge's page with a foot, and Groups; the web's Edit profile
  too, which 13 §15.1 presents as a sheet), so the two never stack
  there. Two sticky Saves sit above the tab bar instead (the web's
  `bottom: calc(60px + …)`): a check-in setup's (§7.1) and a tracker's
  settings' (12); each is an opaque `.scrollFoot` with its own fade, the
  page running on under it and the tab bar under that **[unverified
  that the system's edge effect under the tab bar draws nothing over a
  bottom safe-area inset; if it does, accept it]**.

**iPad**: `AppSidebar` (232 pt wide, 332 at the accessibility text sizes) beside
the same `PlaceTabs` with its tab bar put away. Not a `NavigationSplitView`:
the four stacks could not all stay alive in its detail column, and a place
came back without its page. Do not use `.sidebarAdaptable`: the sidebar must carry New tracker, the dark next-check-in
button and the account, which a tab sidebar can't.

`AppSidebar` top to bottom (port of `ui/shell/Sidebar.jsx` as the shell fills it):

1. Brand: the mark and `Ethogram` (D-14; `AppInfo.name`, 01's
   one constant, the port of `src/constants/app.js#APP_NAME`; the web shell
   passes it to the Sidebar as `appName`), decorative
   (`.accessibilityHidden(true)`).
2. The four places as 44 pt rows, current one on `--fill-on` with
   `.isSelected`, both on the place's own page and on its sub-pages (the
   web's `aria-current` is `"page"` on the place's page and `"true"` under
   it, e.g. Settings under You: `currentSub`; VoiceOver has one selected
   trait, so the port uses `.isSelected` for both); the You row shows the
   unread badge as a trailing count. Group them with
   `.accessibilityElement(children: .contain)` labelled `Main`.
3. **New tracker** outline button (plus icon), trailing key hint `N` when
   shortcuts are on (`Kbd`, `.accessibilityHidden(true)`); opens the New
   tracker cover. Hardware: N (§2.12).
4. **Next check-in** (only on pages other than Home, and only when
   `nextCheckinSummary` is non-nil, and not while booting): the
   `--checkin-sidebar` button (light: the dark `--checkin` #17161D with
   `Start` as plain white words, `--checkin-sidebar-go` transparent; dark:
   the `--checkin-chip` grey with `Start` as the hero's white
   `--checkin-on` button) under the check-in's name (`Evening check-in`,
   read as part of the button), its text (`6 to go`, `Next at
   20:30`, `One is waiting`, `Not yet`) and `Start` + arrow; accessibility
   label `{text}, Start {name}` ("6 to go, Start Evening check-in"). Tap →
   `openCheckin(id)`.
5. Spacer.
6. Account: avatar (custom profile avatar → Bluesky avatar → initials), name
   (`effectiveProfile.displayName` or handle or `You`), `@handle`; tap → You.
7. `SyncStatusView(layout: .sidebar)` under the account.

`nextCheckinSummary` (TrackerKit, port of `useNextCheckin.js`): the soonest
check-in (`soonestCheckin` over this device's settings, with last night's
let-go occurrences read as finished), `progressFor` its occurrence; nil when
nothing is still to ask. Text: `{toGo} to go`; when upcoming and not
`HomeModel.dueSoon(checkin, next, now:cal:)` (05 §2.10; `next` the
`SlotState?` of `soonestCheckin`), `Next at {HH:MM}` with a time and
`Not yet` without; `One is waiting` when waiting. Name `{checkin.name or
"Your"} check-in`; `href` `/check-in/{encodeURIComponent(id)}`. The web
shipped the p618 fix this way: Home's hero and the sidebar both ask
`dueSoon` (a set time later today within `SOON_MINUTES`, 60, of now; never a
random moment), so at 20:20 for 20:30 both read `6 to go`. Vectors (node at
HEAD, a `times` check-in at 20:30 with three trackers to ask, Europe/London):
19:00 `Next at 20:30` · 19:30 (exactly 60 minutes) `3 to go` · 20:20
`3 to go` · 20:40 (due) `3 to go`. `dueSoon` vectors at 20:20: 20:30 today
true · 21:20 today (60 minutes) true · 21:21 false · a random check-in false ·
tomorrow's 07:00 false · a `waiting` state false.

Shell shortcuts: N → New tracker, / → focus the current screen's search
field (screens register one through a `SearchFocus` environment action),
both disabled while booting (§2.12).

Focus after a route change (`useRouteFocus`): native pushes already move
VoiceOver focus to the new screen; Back returns it to the control that
opened the page (§2.17); for the check-in's card changes use
`@AccessibilityFocusState` (§4.8). Drop `SkipLink`.

The browser tab's title (`hooks/useDocumentTitle.js`, P7.3) is not ported
as `document.title`. The web's tab reads `{the screen's h1} · Ethogram`
(`titleFor`: `Home · Ethogram`, `Ethogram` alone with no words), and a
screen whose h1 doesn't say where you are names itself instead. Natively a
screen's `.navigationTitle` is its h1's words (the back button's title too),
and the words a screen names itself with become the scene's title
(`UIWindowScene.title`, which the app switcher and Stage Manager show) while
it is up: Home `Home`, the check-in `{Evening check-in}`, its summary
`{Evening check-in} summary`, first run `Welcome`, the landing `Track anything
in your life`, the sign-in pages `Sign in` / `Create an account`, and
signed out each public page (12, 13). The web's ` · Ethogram` suffix is
dropped: the system names the app beside the scene.

### 2.4 Screen chrome (`Screen.jsx`)

Every web screen is one `<main>` with one `h1`. Natively:

- **Tab roots** (Home, Trackers, Friends, You) draw their own header
  (`TabRootHeader`): optional kicker line (`--fs-secondary` 14/20,
  semibold, `--dim`), the title (Gabarito 800, 34/40 pt phone, 42/48 pt iPad
  (`--fs-title` / `--fs-title-xl`), tight tracking, `.accessibilityAddTraits(.isHeader)`),
  up to two trailing 44 pt round actions. Use `.toolbar(.hidden, for:
  .navigationBar)` on the root and keep `.navigationTitle(title)` for the
  back-button title of pushed pages. Under the title on phone, the sync pill
  on its own line (zero height while synced, and while `SyncWords.shown`
  says the online words should wait, §2.6). A header can leave the pill out
  (`ScreenHeader sync: false`: the offline boot screen, whose title already
  says offline).
- **Sub-pages** (Check-ins, a check-in's setup): system navigation bar with
  the inline title hidden and a large in-content title (28 pt phone, 34 pt
  iPad) drawn by `SubPageHeader`; the sync pill goes in the toolbar's
  trailing item on phone.
- **Content column**: 16 pt side gutter on phone (headings at 22 pt); on iPad
  `clamp(16, 4% width, 48)` padding and a 1120 pt max width, centred.
- Desktop two-column pages (`PageColumns`, `MainColumn`, `Rail`): main
  `flex: 999 1 560`, rail `1 1 300–340` wrapping under the main column when
  narrow: build as `ViewThatFits(in: .horizontal)` choosing `HStack(alignment:
  .top)` (main, rail at 300–340 pt) or a `VStack`.

### 2.5 Flows (`FocusLayout.jsx`, `FocusScreen`, `ui/shell/FocusBar`)

`FocusScreen(name:, surface: .light | .checkin, exit:, title:, step:,
progress:, context:)` is the container every flow uses (check-in, its
summary's error state, New tracker, first run's iPad bar, flow error). Top to
bottom:

1. **FocusBar** (as a safe-area-inset header, not a navigation bar):
   - Phone: a 44 pt round X button on the left (its accessibility label is
     `exit.ariaLabel ?? exit.label`, e.g. `Leave the check-in. Answers so
     far are saved`), then `Progress` (segmented, one per card) or the
     title, then the step count `3 of 6` (hidden from VoiceOver when the
     progress already says it).
   - iPad: X + the exit word (`Leave` / `Cancel` / `Skip`) + a `Esc` key
     hint (when shortcuts are on and a hardware keyboard is attached), the
     progress or title centred, the step count, and on the right the
     `context` (the check-in's name, `Evening check-in`), truncating.
     `surface: .light` on iPad is a 64 pt surface bar with a hairline. The
     button's accessibility label is the same full sentence; the web now
     builds it from the visible word plus hidden text (`Leave` + ` the
     check-in. Answers so far are saved`) so it starts with what is shown
     (WCAG 2.5.3), which the native label already does. The key hint stays
     `.accessibilityHidden(true)`; the shortcut itself is the button's
     `.keyboardShortcut(.cancelAction)` (the web's `aria-keyshortcuts`).
2. A centred `SyncStatusView(layout: .phone, surface: .checkin?)` line under
   the bar (nothing while synced): flows are where most writes happen.
3. The body column: phone gutter; on iPad a 680 pt readable column centred
   (the check-in widens it, §4.3).

`FocusScreen` draws no foot of its own (`FocusLayout.jsx` is unchanged by
#176). A flow with a foot puts it on its body's scroll view with
`.scrollFoot` (10 §6.5), so the page fades into it while it runs on
under it: the summary's foot (§5), first run's (§9, `hint: step`), New
tracker's (12, `hint: step`), Start something together's (13). The web's
arrow above a flow's foot is not drawn; `hint:` flashes the scroll
indicator when a step opens (10 §6.5).

`surface: .checkin` sets `.environment(\.surfaceTone, .checkin)` on the
cover (10: the primitives inside take the check-in's colours) and paints
`--checkin-page` (#17161D in the light theme;
#131218 in the dark theme, the same as dark `--page`: in dark only the
check-in's panels, chips and strip are raised, not its page). While it is up the **status bar content must be
light** in both themes: present the check-in cover from a hosting controller
whose `preferredStatusBarStyle` is `.lightContent` (a small
`UIViewControllerRepresentable` wrapper, or `.toolbarColorScheme(.dark, for:
.navigationBar)` if a navigation bar were present; there isn't one). This is
the native form of `setChromeColor('--checkin-page')`.

Esc (hardware) runs `exit.onClick` (`.keyboardShortcut(.cancelAction)` on the
exit button, which also catches ⌘. ) except while a sheet is open or a text
field has focus.

Present every flow with `.fullScreenCover` (no swipe-to-dismiss; the way out
is the exit button, as spec §4.2 asks). Set
`.interactiveDismissDisabled(true)` defensively.

### 2.6 Sync status (`SyncStatus.jsx`, `syncWords.js`)

TrackerKit `SyncWords.text(online:, pending:, syncing:, unreachable:)`:

| State | Words |
|---|---|
| offline, nothing queued | `Offline` |
| offline, n queued | `Offline · 1 change to sync` / `Offline · 3 changes to sync` |
| backend unreachable at launch (`auth.offline`) | `Can’t reach the server` / `Can’t reach the server · 3 changes to sync` |
| a flush in flight | `Syncing` / `Syncing 3 changes` |
| queued, online | `3 changes to sync` |
| synced | nothing is drawn |

Precedence is the table's order: offline beats unreachable beats syncing
beats queued (`online:true, unreachable:true, syncing:true, pending:3` →
`Can’t reach the server · 3 changes to sync`); `1 change` / `n changes`
(verified with node). The web's first row, `Updating the app` (its launch
update gate, `syncWords.js#UPDATING_WORDS`), is not ported (§2.1).

**When the words are drawn** (P6.18, `syncWords.js#syncShown`, syncStore's
`waited`). Where the pill takes a line of the page (a phone's title row, a
flow's line under its bar, first run's top row) its coming and going would
move what is under the finger, so only what lasts is drawn at once: offline
and the server unreachable. The online words (`Syncing…`, `3 changes to
sync`) are drawn only once changes have waited `waitInterval` (3 s) without a
break, so a write that lands in a moment draws nothing. The sidebar's pill
draws at once.

```swift
// Util/Shell/SyncWords.swift (TrackerKit)
public static func shown(online: Bool, unreachable: Bool, waited: Bool) -> Bool   // !online || unreachable || waited
```

`waited` lives on 02's `SyncStatus` (one timer for every placement, so a
page that appears mid-wait knows): set true `waitInterval` (the web's
`WAIT_MS`, 3 s) after `pending > 0 || syncing` became true and stayed so,
false the moment both clear. Vectors
(node): offline → drawn at once; `pending:3` online → not drawn until
waited; `syncing, pending:2` online → not drawn until waited; any state with
`waited` → drawn. Signed out (§2.15) `SyncStatusView` draws nothing: its
words are about your changes. `SyncStatus.online` follows `NWPathMonitor`
from launch, signed in or out (the web's syncStore now listens to the
browser's events itself).

`connectionOf` → `online | offline | unreachable`. The pill: a 16 pt
offline glyph (`wifi.slash`-like DesignSystem icon) when not online, else an
8 pt `--icon-dim` dot; caption 13/18 bold; `--dim` text (`--ink-3` when
offline). Phone variant: a `--fill` capsule, 32 pt min height. On the
check-in page: `--checkin-dim` on `--checkin-chip`. On a tracker's solid hero
(other file): `--l-on-solid` on `--l-glass`.

The pill is **not** a live region. Only a connection change is announced,
once, 60 ms after it settles: online → `Back online. Your changes are
syncing.`; offline → `You’re offline. Changes are kept and sync when you’re
back.`; unreachable → `Can’t reach the server. Changes are kept and sync when
it answers.` (`AccessibilityNotification.Announcement`). Source: TrackerKit
`SyncState` (`NWPathMonitor` for online; the outbox count; the flush flag) and
`AuthSession.offline`.

### 2.7 The running clock strip (`RunningClock.jsx`)

Shows the one running clock (`store.runningTimer`, the PDS singleton) on
every screen **of the shell** except its own tracker's page (which draws the
same clock with its own Stop). The web hides it only on the tracker's plain
page path (`trackerPath(uri)`, trailing slashes ignored), so the tracker's
`/history` and `/edit` sub-pages still show it. It is never drawn in a flow
(the check-in, its summary, New tracker, first run: FocusLayout has no strip;
the time card shows the clock itself), nor while booting, nor signed out
(`PublicLayout` has none); natively the covers hide the tab accessory
anyway. The web scrolls a control that takes keyboard focus behind the
strip clear of it (`app/useFocusClear.js`, WCAG 2.4.11); natively the
accessory and the `safeAreaInset` bands are outside the content's safe area,
so a focused control is never under them and nothing is ported.

```
● Reading · Fiction ⌄                    42:00   ■ Stop
```

- Where: phone → `.tabViewBottomAccessory` (above the tab bar); on a page
  that hides the tab bar → a `safeAreaInset(edge: .top)` band under the
  status bar; iPad → a sticky band at the top of the detail column
  (`safeAreaInset(edge: .top)` on the detail `NavigationStack`). The web
  put its strip at the top on such a page too until 2027-01-01; it now
  keeps it at the bottom, lying over the page's own foot, which grows by
  the strip's height (`app/usePageFoot.js`, web spec §10.56). Not carried:
  00 §8, I-150.
- Content: the band is the tracker's tint (`--l-tint`) with `--l-ink-deep`
  text; a 10 pt pulsing `--l-solid` dot (pulse off under Reduce Motion,
  decorative); the tracker's **name** as a button that opens its page
  (`openTracker(uri)`); when the tracker has categories, ` · ` then a compact
  `Menu`/`Picker` of the categories (`categoryChoices(cats, current)`),
  accessibility label `Category of the running {name} session`, changing it
  calls `setClockCategory(c ?? nil)`; with no categories but a stored
  category, ` · {category}` as text; the elapsed time `42:00` / `1:06:12`
  (`formatElapsed`, Gabarito 800) rendered with
  `Text(timerInterval: startedAt...distantFuture, countsDown: false)` so it
  ticks without a 1 s timer; a `Stop` button in the label's solid with a stop
  glyph (accessibility label `Stop {name}`, busy label `Stopping`).
- A clock on a tracker in a space never syncs (`isLocalClock`): a second line
  `Only on this device`.
- The elapsed time's accessibility: one element `{name}, running for 42m`
  (`formatDuration`), not updated live (`.accessibilityLabel` recomputed on
  focus only; do not post announcements every second). The strip is
  `.accessibilityElement(children: .contain)` labelled `Running clock`.
- Stop: `stopClockWithToast()` (TrackerKit wrapper): reads the elapsed
  seconds from `startedAt` before stopping, stops, and on `ok` toasts
  `Logged {formatDurationPadded(secs)} of {name}` (success, 2.5 s; `name` is
  the tracker's, else `the other tracker`); returns nil when no clock runs.
  Its sibling `startClockWithToast(tracker, category:)` (one-tap Start, §3.5)
  starts in `category` or, when omitted, the tracker's last session's
  category still in its list (`lastCategoryFor`); when another tracker's
  clock was running it toasts `Logged {1h 06m} of {Other}. {Name} is running
  now.` (success, 3.5 s; `This tracker` without a name).
  The strip disappears with the clock; move VoiceOver focus to the screen's
  header (`@AccessibilityFocusState`).
- **Native addition (recommended):** start a Live Activity (21 §11.2's
  `TimerActivityAttributes` through `TimerActivityController`, ActivityKit)
  whenever `runningTimer` becomes non-nil, with the same name, category and
  a `Text(timerInterval:)`; its Stop button is 21's `StopTimerIntent`
  (a `LiveActivityIntent`), running the same stop as
  `stopClockWithToast`. End it when the clock stops on any device (the next
  `load()` clears it), and when the account changes (§2.1, P9.1): the
  activity belongs to the account that started it, so a switch or a
  carry-on ends it at the hub's `leaving` (`end(accountDID:)`), and the
  next account's own running clock starts its own at its `arrived`
  (`reconcile(with:accountDID:)`; 02 §3.10, row 3; 21 §3.5). 21 owns it.

### 2.8 Overlays (`overlays.js`, `OverlayHost.jsx`)

`OverlayCenter` (`@MainActor @Observable`, app target; the pure hold rule is
TrackerKit `OverlayQueue.holdsCompose(route:, openCount:)`):

- `open: [Overlay]`, `held: [Overlay]`, where `Overlay = { id, kind: .compose
  | .log | .report | .import | .accounts | .library, payload, busy }`.
- `openLogSheet(trackerUri: String? = nil, date: String? = nil, rkey: String?
  = nil, edit: Bool = false)` → kind `.log`. (On the web `openLogSheet` takes
  only `trackerUri` and `date`; History's Edit calls `openOverlay('log', {
  trackerUri, date, rkey, edit: true })` directly. The native signature merges
  the two; `LogSheet` reads all four.)
- `openReport(target)` → kind `.report` (moderation file draws it); `target`
  is `{ type: account|tracker|entry|comment|challenge, did, uri?,
  collection?, handle?, name?, trackerName? }`.
- `openImportSheet(trackerUri)` (P8.6) → kind `.import`, payload `{
  trackerUri }`: a workout's Import from a file, the sheet 12 draws
  (`screens/tracker/workout/ImportSheet.jsx` over 09's
  `useWorkoutImport.js`), opened from Import beside Edit on your own
  workout's page. It is an overlay rather than a sheet the page owns so
  that, like the log sheet, it outlives the page under it and (web only)
  holds an app update while it has workouts read. Natively the sheet's
  model (09's `WorkoutImportState` in the app's `WorkoutImportViewModel`,
  C-186) claims no overlay and is dropped with the sheet, so the
  bytes read never outlive it.
- `openAccounts(intent: AccountsIntent? = nil)` (P9.1, overlays.js
  `openAccounts(intent = null)`) → kind `.accounts`, payload `{ intent }`:
  the Accounts sheet (§11.3), opened from the Accounts row in You and
  Settings (13 §11.2). `AccountsIntent` has one case, `.add`, which opens
  the sheet on Add an account; nothing passes it yet (web the same).
- `openLibrarySheet(_ trackerUri: String, uri: String? = nil, film:
  FilmWork? = nil)` (P10, D-31; overlays.js `openLibrarySheet(trackerUri,
  { uri = null, film = null } = {})`) → kind `.library`, payload `{
  trackerUri, uri, film }` (each absent one nil): a Books or Films
  tracker's sheet, which 14 draws (14 §2.11's router: the book sheet, the
  film sheet, or the gone sheet; `uri` names a book or a film log to edit,
  `film` a watchlist row's work, 14's `FilmWork`). Opened from the one tap
  on Home (§3.5), Trackers and the board (12), the page's foot and its
  shelf, diary and watchlist rows (12, 14). It is an overlay for the
  import sheet's reason: it outlives the page under it. Natively the
  sheet's model (14's `LibrarySheetViewModel`, 14 §3.10) claims no
  overlay and holds no app update (C-186): the web's `useLibrarySheet`
  marks its overlay busy while the sheet holds a draft or saves, which
  the port drops. Vectors (check-shell group `overlays · the import sheet
  (P8.6)`, L589; L606 to L608): `openLibrarySheet(RUNS, { uri:
  'at://did:plc:me/buzz.bookhive.book/3k' })` opens one overlay of kind
  `library` with the payload `{ trackerUri: RUNS, uri:
  'at://did:plc:me/buzz.bookhive.book/3k', film: null }`.
- `openAddSheet()` (web D-72) → kind `.add`, no payload: the sheet behind the tab
  bar's plus (§2.20). One at a time: a second press answers the one that is open.
  It is in `OVERLAY_NEEDS_ACCOUNT` too.
- `findOverlay(kind, same, taken:)` (web): the newest open overlay of a
  kind whose payload `same` accepts and whose id is not in `taken`, else
  nil; the web's import sheet uses it to find its own id for the web's
  `setOverlayBusy`. Vectors (`t3.mjs`): over `[ov1 log a, ov2 import w,
  ov3 import w]`, `findOverlay('import', trackerUri == 'w')` → `ov3`; with
  `taken: [ov3]` → `ov2`; another tracker → nil; `findOverlay('log')` →
  `ov1`. **Not ported** (C-186): natively the presented sheet is
  handed its `Overlay` (and so its id) when `OverlayHost` builds it, and
  there is no `setOverlayBusy` on iOS.
- `composeHandler(payload)` is registered at launch with the composer
  registry (web `state/uiStore.js#setBskyComposeHandler`; 02-store's
  `ComposeRequests.setHandler`), which drains anything queued before it
  (cap 5, oldest dropped): every composer request is **held**, and released
  when nothing holds it. Ids are `ov{n}` from one counter shared by open and
  held overlays.
- `holdsCompose`: true while the check-in **cards** are on screen
  (`FlowRoute.checkin`, not `.checkinDone`; web: the trimmed path matches
  `^/check-in/[^/]+$`, so `/check-in/ev/` holds and `/check-in/ev/done`
  doesn't) and while any other overlay is open. Re-evaluate on every route
  change and overlay change; release the oldest held one. A kind nothing
  draws closes itself at once so it never blocks the queue.
- `closeAllOverlays()` on sign-out and on every account change (§2.1,
  P9.1): the web's reload drops them all, held ones included, so a
  composer request held for one account never opens as the next.
- **Signed out** (D-22, `overlays.js#OVERLAY_NEEDS_ACCOUNT`, now
  exported: `compose`, `log`, `report`, `import`, `accounts`, `library`,
  in that order, read by `OverlayHost.jsx#NEEDS_ACCOUNT`; check-shell L602
  compares it sorted, `['accounts', 'compose', 'import', 'library', 'log',
  'report']`, and L609 that it is frozen): every kind drawn today acts as
  the account (the composer posts, the log sheet logs, a report is sent as
  you, an import writes rows, the Accounts sheet switches from the account
  you're in, the library sheet writes Bookhive's or Popfeed's records), so
  while `isSignedOut` none is presented: one asked
  for is closed at once, before it draws, and the held ones are released
  into `open` first and closed there too, so nothing holds the queue back.
  Signed out, the accounts on this device are Welcome back's (§11.1).
- Busy flags exist on the web only to defer a PWA reload; there is no
  equivalent on iOS, so there is no `setOverlayBusy` (C-186); drop the update
  deferral (the import sheet's and the
  library sheet's holds included: an App Store update never reloads a
  running app).

`OverlayHost` presents the topmost open overlay with
`.sheet(item: $center.presented)` (the web draws every open overlay at once,
stacked; one presented sheet at a time is the native equivalent, the rest
wait in `open` order):

- `.log` → `LogSheet` (§8), as tall as what is in it (D4b; as built, in place of the detents `[.medium, .large]`), once `.large`
  for a journal/form/session, `.medium` otherwise; on iPad a centred
  form-sheet (`.presentationSizing(.form)` / `.formSheet`, max 520 pt,
  spec §10.4).
- `.compose` → `ComposerSheet` (§2.9), detent `.large`.
- `.report` → `ReportSheet` (moderation file).
- `.import` → 12's import sheet, detent `.large` (a list of files and their
  workouts; on iPad the same centred form-sheet as the log sheet).
- `.accounts` → `AccountsSheet` (§11.3), detents `[.medium, .large]`
  starting `.medium` (`.large` on Add an account, with the keyboard up);
  on iPad the centred form-sheet; `interactiveDismissDisabled` while a
  switch runs (the web disables Close then). As built the sheet is as tall as
  its step, which is how the web's sits.
- `.library` → 14's `LibrarySheet(trackerURI:, uri:, film:)`
  (`Screens/Tracker/Library/`, 14 §9.1, drawn in 14 §7 to §9; the web's
  `OverlayHost` loads it lazily, check-shell L626), built from the
  payload's `trackerUri`, `uri` and `film`; detent `.large`
  (a search with the keyboard up, then a form), on iPad the centred
  form-sheet as the log sheet's.
- A sheet that fails to load data (offline before its tracker exists) closes
  and toasts: offline `That needs a connection the first time. Try again
  when you’re back online.`, else `Couldn’t open that. Try again.` (error,
  5 s). (On iOS there are no chunks to miss; keep the copy for a model that
  throws when building.)
- Sheet anatomy (spec §4.1): grabber (system `.presentationDragIndicator(.visible)`),
  32 pt top corner radius (`.presentationCornerRadius(32)`), title +
  optional description + optional leading icon, the body, the primary in the
  foot (a bottom `safeAreaInset` bar). The body fades at whichever edge
  hides more (`SheetScaffold`'s `.scrollEdges()`, 10 §9.7 and §6.5; #176's
  every-sheet scroll edges), so no sheet here draws a fade of its own. Scrim `rgba(23,22,29,.45)`: use the
  system dimming. Focus moves into the sheet and back to the opener on close
  (system). Esc closes (system `.cancelAction`).

### 2.9 The Bluesky composer (`Composer.jsx`, `useBskyCompose.js`, `utils/shareCompose.js`)

Opened only through `OverlayCenter` (held during a check-in). Payload:
`{ kind: log|challenge|invite, message, mentions?, embed?, link?, ogImageUrl?,
trackerUri?, firstRun?, subject?, visibility?, omitted?, omittedAll? }`.

Refused before it draws (and closes at once): nothing composable
(`isComposable`), or the payload names a space (`namesSpace`); the second
toasts `That’s in a private space, so it isn’t posted to Bluesky.`

Layout (a `.large` sheet; iPad form sheet):

- Title `Post to Bluesky`. Description, only for a first-run preview
  (`firstRun && trackerUri`): `Post this one, and {Name}’s later posts go
  out without asking.` (`firstRunLine`; `this tracker’s` without a name).
- **Message**: a `TextEditor` (5 lines tall min) labelled `Message`, seeded
  with `payload.message`; under it the budget hint (`275 left`, or `167
  left, mentions included` when postable mentions count); when over, the
  field's error `Too long by {n}. A Bluesky post holds {max} characters.` /
  `… characters, mentions included.` (grapheme budget: TrackerKit
  `RichText.postBudget`, 300 max). On iPad (hardware keyboard) the field takes
  focus with the caret after the seeded words; on phone it doesn't.
  Read-only while posting.
- **Mentions** (when any): label `Mentions`, a wrapping row of removable
  chips: `@mira.test` (remove `Remove @mira.test`), `Looking up
  did:plc:nob7…` while a DID's handle resolves, `Couldn’t find {who}, so they
  aren’t mentioned` when it can't. `{who}` (`mentionName`) is `@handle`,
  else the display name, else `shortDid` (a DID over 16 characters cut to
  its first 15 + `…`), else `Someone`. A mention given by DID alone is
  resolved with `resolveDidToHandle` (status `finding` → `ok` | `missing`).
  The draft reseeds only when a payload with a different
  `kind|message|link|trackerUri|mention DIDs` arrives. Removing one moves
  focus to the next chip's remove button, else the previous, else the message.
- **Link card** (when `embed.external`): image on top once loaded (the
  image is `payload.ogImageUrl`, not the embed's thumb; `AsyncImage`,
  hidden on failure or 1 px), host (`hostOf(payload.link)`, else of
  `embed.external.uri`), title, description; accessibility label
  `Link card`.
- `Copy link` (secondary, small) when `payload.link`: `UIPasteboard.general.url`;
  toast `Challenge link copied` / `Invite link copied` / `Link copied`
  (success, 2 s); failure `Couldn’t copy the link` (error).
- The one privacy sentence (`PrivacyNote kind: .public`) from
  `composerPrivacy`, the first that applies, in this order: `Bluesky posts
  are public, so your answers are left out.` (`omittedAll`) · `Bluesky posts
  are public, so {n} trackers that aren’t public are left out.` (more than
  three `omitted`) · `Bluesky posts are public, so {A, B and C} is/are left
  out.` (one to three) · `{Name} is off your profile, but this post is public
  on Bluesky.` (`This tracker` for an unnamed one) ·
  `Bluesky posts are public, and @{handle} is told.` · `Bluesky posts are
  public, and the people you mention are told.` · `Bluesky posts are public:
  anyone can see this one.`
- Why Post waits (a line with the alert icon by Post, except "over", which
  is the field's error): `This is in a private space, so it can’t go on
  Bluesky.` · `Sign in to post to Bluesky.` (no session, and since P6.18
  also a session the backend has ended: `signedIn` is false while
  `auth.needsSignIn`) · `You’re offline. Posting needs a connection.` ·
  `Write something to post.` Announce once when it starts to
  wait (`blockerAnnouncement`; `Too long for a Bluesky post.` while over;
  nothing for empty).
- Foot: `Not now` (first-run) / `Cancel`, and `Post` (full width, busy label
  `Posting`). Post is never `.disabled` (it keeps focus and reads why it
  waits): use `.accessibilityHint(reason)` and ignore taps while blocked.
- Post → `PostService.sendComposedPost` (NET, never the outbox; only the
  postable mentions, those with a handle, are sent). Posted:
  close, `markTrackerShared(payload.trackerUri)` whenever the payload has a
  `trackerUri` (not only a first-run preview: the web calls it for any post
  that names a tracker), toast `Shared to Bluesky`
  (success, 6 s) with `View` opening `https://bsky.app/profile/{handle}/post/{rkey}`
  (`bskyPostUrl`) via `openURL`. Not posted: the draft stays, the line
  `That didn’t post. Your message is still here, so you can try again.`
  (alert icon), focus stays on Post.
- Dismiss (Not now / Cancel / swipe down / Esc) during a first-run preview
  records nothing and toasts `Not posted. You’ll see {Name}’s next post
  before it goes out.` (info, 8 s) with `Turn off` →
  `saveShareConfig(t, share + enabled: false)` and toast `{Name} won’t post to
  Bluesky.` (`This tracker` without a name). Swipe-to-dismiss is disabled
  while posting (`.interactiveDismissDisabled(posting)`).

### 2.10 Toasts (`Toaster.jsx`, `useStateToast.js`, `state/toastStore.js`)

TrackerKit `ToastCenter` (`@MainActor @Observable`; the store pushes into it;
02 owns it, 00 §3.12): `push(message, type: .info|.success|.error = .info,
ttl: 3.5s, action: (label, handler)? , dismissible: true) -> id`,
`dismiss(id)`. `ttl == 0` is sticky. Since P7.3 it also has `hold(_ id:,
_ held:)` (the web's `holdToast`) and `actionTTL` (8 s, `ACTION_TTL`): a
timed toast's clock stops while it is held and runs on with what was left
when let go (WCAG 2.2.1), and a toast with an action lives at least 8 s,
whatever ttl it was pushed with. `isShowing(_ id:)` (`toastShowing`) says
whether one is still up.

**Leaving** (#167, `toastStore.js#LEAVE_MS` = 160 ms): `dismiss(id)` no
longer drops the toast at once. It marks it `leaving` (its clock stopped),
and a timer, never the animation's end, removes it 160 ms later, so a
backgrounded app or Reduce Motion never leaves one behind. A toast already
leaving, or not there, is never dismissed twice (a second `dismiss` is a
no-op). `isShowing` is false from the moment it starts to leave, so a
caller that takes its toast down (the "made" toast, a retracted
celebration) reads it as gone at once. 02 owns `ToastCenter`; the toast
carries `leaving: Bool`.

`ToastHost`:

- Position: phone, above the tab bar and the clock accessory (bottom, 16 pt
  gutters), above a page's own foot or a sticky Save; while a sheet is open,
  at the top (the web moves them up so a sheet's foot isn't covered); iPad,
  bottom trailing, in the band right of the page's main column where one is
  marked (at least 280 pt wide), as beside a dialog. Stack newest last. On
  the check-in's page they sit at the top: on phone under the FocusBar,
  over the card's head; on iPad top trailing beside the card's column.
- **A toast that stays** (`dismissible == false`: signed out, the first load
  failed) makes room for itself (WCAG 2.4.11). `ToastHost` measures the
  staying toasts and publishes their height and a 16 pt gap to the main
  window's root (10 §9.7: the web's `--toast-room`, `--toast-foot-room`,
  `--toast-hold` and `--toast-band` are this); everywhere but the check-in
  the shell's content and a flow's body take it as extra bottom inset
  (`.safeAreaPadding(.bottom, h)`), so the page's end and a focused control
  clear it; a page's own foot grows under it by just its room over that
  foot; a sticky Save keeps its height. On iPad it counts only while the
  toast reaches over the main column (no `MainColumn`, or a band under
  280 pt), and while a sheet has the toasts at the top the room stays as it
  was.
  On the check-in on phone it comes first under the bar and what is under
  the bar (the sync line, then the card or the state) moves down by its
  height and the gap (the web's `--toast-hold`), in every state of the
  check-in; a brief toast lays over the card's head for its 3.5 s and moves
  nothing (owner, 2026-10-20, spec §10.5).
- Look: ink text (15 pt / 600) on `--surface`, a 1 pt `--line` ring plus the
  dialog shadow, **16 pt radius** (`--r-field`), min height `--field-h`,
  max width `--dialog-max`. Error: a 1.5 pt `--ink` ring instead of the
  `--line` one, the 20 pt alert icon leading, hidden prefix `Error: ` in the
  accessibility label. **Never red.**
- An action button (one), then a close button (`Dismiss`) unless
  `dismissible == false`. The action runs, then the toast goes (even when
  the action throws).
- **Held while in use** (`Toaster.jsx#ToastItem`): while VoiceOver or Full
  Keyboard Access focus is inside a toast, or a finger or pointer is on it
  (`.onHover`, a long-press gesture), call `toasts.hold(id, true)`; when
  both have left, `toasts.hold(id, false)`. None waits for ever.
- **Pushed away** (`utils/toastSwipe.js`, `Toaster.jsx#useSwipeAway`;
  `ToastSwipe` in TrackerKit, `ToastDrag` in `ToastHost`): a finger drags a
  toast that can be closed along the way it first went, sideways or up and
  down, and the toast fades as it goes (to 0.35 at 117 pt). Up or down it
  follows toward the edge it came from and resists the other way (a fifth of
  the move). Let go past 48 pt, or in a flick (over 16 pt at more than 400 pt
  a second), it goes on the way it was going as it fades; short of that it
  settles back. A touch is a drag once it has gone 8 pt, or 16 pt where it
  went down on the action or the close button, which a finger that shifts as
  it presses must still press; the button under a finger that dragged is not
  pressed as it lets go. A touch the system takes away settles back. One that
  stands for a state can't be pushed. VoiceOver has the close button.
- **Focus when it goes**: a toast that goes with VoiceOver focus inside it
  (its action or close pressed, or taken down by what pushed it) posts
  `AccessibilityNotification.LayoutChanged` so VoiceOver lands back on the
  screen (the web hands focus to `<main>`), unless a sheet is open, which
  keeps it. `ToastHost` draws in its own overlay `UIWindow` above the key
  window (pass-through except on toasts, 10 §9.7), so toasts stay visible
  and live over sheets and covers. Geometry, widths (iPad `min(420, band)`,
  never under 280) and the rise are 10's `ToastView`.
- The region is one container labelled `Messages`. Each new toast is
  announced (`AccessibilityNotification.Announcement`). The web's toast
  region is one polite live region for every type (errors included); a
  native `.high` priority for errors is an addition, not parity.
- **Going** (#167, `Toaster.jsx`, `ui/Toast.module.css#toastOut`): a
  leaving toast stays drawn for its 160 ms as a removal transition, fading
  out and sinking 8 pt over `--dur-fade` (120 ms, `--ease-in-out`; 10's
  motion tokens; under Reduce Motion `--motion-slide` is 0, so it only
  fades). While leaving it takes no touch
  (`.allowsHitTesting(false)`), is hidden from VoiceOver
  (`.accessibilityHidden(true)`, the web's `inert` and `aria-hidden`), and
  VoiceOver focus moves on at once rather than after the fade (the
  focus-when-it-goes rule above runs on `dismiss`, not on removal). The
  staying-room measurement and the band ignore a leaving toast, so the page
  never waits on one that is going.
- Haptics: none for toasts (celebrations have their own).

`StateToast(show:, message:, type:, action:)` (port of `useStateToast`):
while `show` holds, exactly one sticky, non-dismissible toast; a changed
message replaces it; it goes when `show` goes; if its action ran and the
state still holds, it comes back. Used by:

- **SignInPrompt** (`auth.isAuthenticated && auth.needsSignIn`; type info):
  online, `You’ve been signed out. Your changes are kept on this device until
  you sign in again.` (reason `expired`, and any unknown reason) or `Sign in
  again so your changes can sync. They are kept on this device until then.`
  (reason `reauth`) or `Sign in once more so the app can save your changes.
  They are kept on this device until then.` (reason `scope`, new with #166's
  granular scopes: the proxy refused a write to one of the app's own
  collections with 403 `SCOPE_MISSING` and `base: true`, so the grant is
  older than the app's scopes; 03 owns the reason, `signInReason`
  `expired | reauth | scope`), action `Sign in` →
  `auth.login(session.handle ?? session.did)`, which never throws (03
  §3.4, C-137): once it returns, an `authError` that isn't nil and
  doesn't read as cancelled toasts `signInErrorWords(authError)` (error;
  §11.1; the web toasts a throw's message, or `Couldn’t start signing
  in.`, which has no iOS case). Offline (whatever the
  reason) `You’ve been signed out. Sign in again once you’re back online.
  Your changes are kept on this device.` with no action (signing in needs
  the network); the action comes back with the connection.
- **LoadErrorPrompt** (`auth.isAuthenticated && !auth.needsSignIn &&
  store.status == .error && !store.retrying` and no screen drawing its own
  card, `LoadErrorCenter.cardShown == false`, §2.16): online, `Couldn’t read
  your trackers from your account. Anything you change is kept on this
  device.` (error), action `Try again` → `store.refresh()` (errors
  swallowed; a second failure brings the toast back); offline, `Your
  trackers load when you’re back online. Anything you change is kept on this
  device.` (info, no action: the reconnect resync loads the account). With
  the session ended `SignInPrompt` is the way forward and this one stays
  away. It waits 120 ms of the condition holding before it shows (the web
  also waits up to 5 s while the route's screen is still loading its code;
  no native equivalent), so a screen's card is seen first and the toast
  never flashes up.

### 2.11 App-wide effects (`effects/*`, `useBoot.js`)

`AppEffects` is a view modifier on the root (or an `@MainActor` object
started from `TrackerApp`) that:

- **Boot** (`useBoot`): when authenticated with a DID,
  `store.initTrackers(agent:, did:, handle:)`,
  `NotificationStore.initNotifications(did)`, `SpaceStore.initSpaces(client,
  did)` (all idempotent per DID). P9.1: it initializes a DID only while
  nothing is bound (a launch, a sign-in from signed out); with an account
  bound, another DID comes only through `switchStores(to:)` (02 §3.9,
  §3.10), so the boot glue never swaps the stores itself. Refresh
  notifications when the app becomes active, at most once a minute.
- **Foreground resync** (`useForegroundResync`): on `scenePhase == .active`
  → `store.refresh()` (min interval as the store defines). Also
  `BGAppRefreshTask` to flush the outbox and reschedule reminders (§7.4).
- **PreferencesSync**: when `preferences.value` changes, apply `theme`
  (`system`, `light`, `dark`; anything else is system) through
  `ThemeController` and `haptics` (`!= false`) to `Haptics.enabled`, skipping
  repeats.
- **LevelWatcher**: when `useLeveling` (TrackerKit `LevelingModel`) is
  ready and the level holds for 1.5 s, and a load this session came back
  complete (`loadedAt`), it does what `LevelClaim.step` says
  (`utils/levelClaim.js#claimStep`): a rise over the highest mark → toast
  `Level {n} · {title}` (info, 8 s; title = `titleUnlockedBetween(from, level)
  ?? titleForLevel(level)`) with `See it` → `openAchievements()`. Two marks,
  neither ever lowered: the progress record's `claimedLevel`
  (`markLevelClaimed`), which is public and so holds at most the level other
  people see (`publicLevel`), and this device's `levelSaid` (`markLevelSaid`,
  in the snapshot), your own level whole. The first level ever read is taken
  without a word, and so is the first on a device with no mark where private
  spaces make up part of it. Waits while celebrations are held (§4.1) unless
  nothing was ever said.
- **GoalWatcher**: on every store change while ready, read (and, while not
  held, say): diff
  `Completions.snapshot(trackers, entriesByTracker, now:, partsState:,
  prev:)` (04 §2.18.3, `completions.js`'s `completionSnapshot(trackers,
  entriesByTracker, { partsState, prev, now })`; `now` is the store's
  clock, the web's `new Date()`) against the baseline (first snapshot
  silent). When a load came back since the last look (`settledAt` changed), what
  it moved becomes the baseline first (`Completions.rebaseOnLoad(baseline,
  before: the last look, after: this one)`, web `574c75f2`), so a goal met on
  another device or in the web app is never said at launch as if just done here;
  what a hold kept back from before the load still is. It celebrates a goal first met, a project reaching all its
  steps, a daily yes-or-no passing a streak milestone, and a goal's
  checkpoint first reached (P9.2, D-30). A goal reading a private column waits for the private parts
  (`partsState`, 02's `usePartsState`): until they are read this session the
  snapshot keeps that tracker's last value from `prev` (its checkpoints
  too), or leaves the tracker
  out when `prev` has none (so the first snapshot after the parts arrive is
  its baseline), and a project whose progress is undecided because a linked
  step's goal waits the same way waits too; so reading the parts later never
  celebrates a goal met long ago, and never retracts one:
  `Completions.events(prev:next:trackers:)` → `celebrate(title:)` with
  `{completionTitle} · {name}` (the tracker's name; the title alone when
  it has none) for the first event, plus `, and {k} more` for several.
  `completionTitle` (04 §2.18.3, `Completions.title`): `Goal reached`,
  `Project complete`, `{n}-day streak`, and a checkpoint's `{name}
  reached`, or `Checkpoint reached` when it has no name. A log passing
  several checkpoints says the furthest; one that meets the goal says only
  `Goal reached`; a checkpoint is said only when the snapshot before knew
  it as not reached, and an edit to the goal (04's `goalSignature`
  changed: a lower target, Start again and its Undo, a checkpoint added
  below the figure, Counts moved) is never a completion, only a new
  baseline. While held, the baseline stays, so what the check-in
  completed is said once on the summary. **Retraction** (P6.18): outside a
  hold, the watcher keeps the last celebration's id and events; when a
  later snapshot shows one of them no longer true (a goal or project no
  longer met, or its tracker gone; a streak back under its milestone; a
  checkpoint no longer reached, gone from the goal, or its tracker gone:
  `snapshot.checkpoints[uri]`'s mark for the event's `key` is not
  `reached == true`; a second tap that undoes it, a write the server
  refused and the store reverted, an edit that deletes the checkpoint),
  it calls `CelebrationCenter.retract(id)` and forgets them. The web
  passes the first event's `kind` with the celebration; nothing reads it,
  so the port drops it. The web's watcher also writes down what was reached
  (P21.3); here 02 §2.24's `ReachedRecorder` does, window or none (C-305).
  Vectors (`1113w/watcher.mjs`: `GoalWatcher.jsx`'s title and
  `completionUndone` run verbatim over check-timeprojgame's fixture, the
  groups `checkpoints: where each stands, by its figure and day
  (completionSnapshot, checkpointKey)` L592, `checkpoints: one first
  reached is a completion of its own (completionEvents)` L605 and
  `checkpoints: the toast’s words (completionTitle)` L680, which pass;
  now 2026-12-17T12:00Z, `TZ=Europe/London`; Books: a reach on a total,
  24 books by 31 Dec from 1 Jan, checkpoints `10` by 30 Jun, `15`
  `Halfway`, `20` `Almost there`; 8 logged on 1 Feb, then one log on 16
  Dec):

  | Log on 16 Dec (total) | Events | Toast |
  |---|---|---|
  | 3 (11) | the first checkpoint, `10\|2026-06-30`, unnamed (late, but reached) | `Checkpoint reached · Books` |
  | 8 (16) | `15\|` (passes two: the furthest) | `Halfway reached · Books` |
  | 13 (21) | `20\|` (passes three: the furthest) | `Almost there reached · Books` |
  | 20 (28) | the goal alone | `Goal reached · Books` |
  | 8 (16), the tracker unnamed | `15\|` | `Halfway reached` |
  | Books 3 and Films (the same goal) 8 | two checkpoints | `Checkpoint reached · Books, and 1 more` |

  After `Halfway reached · Books`: the log undone (back to 8) retracts it;
  one more book (17) does not; an edit deleting Halfway while the toast
  may be up retracts it.
- **Celebration**: a pending celebration (handled once per id, then
  cleared) → haptic (web `haptic('celebrate')`, the vibration pattern
  `[12, 30, 12, 30, 24]` ms; natively `.success` via
  `sensoryFeedback`/`UINotificationFeedbackGenerator`, only if haptics on)
  and a toast of its title (success, 4 s). No confetti, no modal. A
  retracted celebration (`celebrationStore.js#retractCelebration`: dropped
  if still deferred or pending, else published as `retracted`) takes its
  toast down if it is the one last said, so `Goal reached` never sits beside
  `A change couldn’t be saved and was reverted.`; `celebrate` returns the id
  for this.
- **ReconcileTimerWatcher**: for each new `timerConflicts` key
  `trackerUri::startedAt` (latched for the session), unless that tracker's
  page is the current route: toast `A timer was stopped on two devices` (info,
  8 s) with `Resolve` → `openTracker(uri)` with focus target `reconcile`.
- **Reminders sync** (§7.4): reschedule local notifications on launch, on
  active, on check-in config change, on time-zone change
  (`NSSystemTimeZoneDidChange`), and route a tapped reminder in-app.
- **An account change** (P9.1, §2.1): the web reloads, so every effect
  starts from nothing; natively the shell's row of 02's account-change hub
  (02 §3.10, C-129, row 2) drops each effect's per-account state at
  `leaving` (`.switched`, `.signedOut`), and none watches `store.did` to
  do it. Boot does not run again: `switchStores(to:)` has initialized the
  next DID's stores; the GoalWatcher's baseline and last
  celebration, the LevelWatcher's held level, the ReconcileTimerWatcher's
  latched keys and any pending or deferred celebration are dropped (so
  the next account's first snapshot is silent, and nothing of the last
  account's is said or retracted under the next); `OnboardingState` is
  closed and a `FirstRunModel` in progress is discarded; PreferencesSync
  applies the new account's theme and haptics as its record lands (until
  then the cached `ui-theme`, §2.13); the sign-in and load-error
  prompts reset with `LoadErrorCenter`.
- Dropped: `RouterBridge` (the router is a global object), `ScrollRestoration`
  (native stacks keep scroll), `useAppUpdater`/PWA reload and the launch
  update gate (`utils/updateGate.js`, `sealUpdateGate`) with its reveal
  (`app/useBootReveal.js`, `gate.js#drawnPhase`, #172, §2.1), `PageTransitions`
  (View Transitions bookkeeping, §2.18), `preloadScreens` (no chunks),
  `useKeyboardInset` (SwiftUI keyboard avoidance), `SkipLink`.

### 2.12 Hardware keyboard (`keyboard.js`)

Spec §8 and D-17: single-key shortcuts, switchable off per device
(`CheckinDevice.keyboardShortcuts`, UserDefaults
`tracker-keyboard-shortcuts`, default on; the setting row lives in You).
On iOS these matter on iPad with a keyboard and for Full Keyboard Access.

`ShortcutLayer` = a stack of handler maps; newest wins; a handler may return
`.ignored` to pass down (web: `return false`). Implement with
`.onKeyPress(keys:phases:action:)` on the focused screen container plus
`.keyboardShortcut` for discoverable commands. Rules (all from the web):

- Character keys (letters, digits, `/`, Space) only when the setting is on;
  Escape and arrows always.
- Nothing while a text field is first responder, with ⌘/⌃/⌥ held, during
  marked text (IME), or while a sheet is presented (the sheet owns its keys).
- Space never steals from a focused button; digits never reach into a
  focused picker/segmented control.

Bindings in this slice: Shell N (New tracker) and / (search); Home Space
(start the hero, §3.4); check-in 1–9 (rating answers), ← (Back), N (Add a
note), L (Later / Next), Esc (Leave); summary Esc (Done); first run Esc
(Skip, iPad only). Show the key hints (`Kbd`) only when a hardware keyboard
is connected (`GCKeyboard.coalesced != nil`) and shortcuts are on; hints are
`.accessibilityHidden(true)`.

The shell also sets `EnvironmentValues.hardwareKeyboard` (10 §3.1, 10
§6.5) at the scene root, from the same signal (`GCKeyboard.coalesced !=
nil`, read again on `GCKeyboardDidConnect` and `GCKeyboardDidDisconnect`)
and without the shortcuts setting: while it is true the scroll edges'
fades (`.scrollFoot`) and masks (`.scrollEdges`) lift, the port of the
web's rule that they lift while keyboard focus is on the page (spec §8,
#176).

Also register them as `UIKeyCommand`s with titles so they appear in the ⌘
hold-down overlay: `New tracker`, `Search`, `Start check-in`, `Answer 1…5`,
`Back`, `Add a note`, `Later`, `Leave`.

### 2.13 Theme (`theme.js`, `PreferencesSync`)

- Choices `system | light | dark` (`THEME_CHOICES`); cached in UserDefaults
  `ui-theme` for the first frame; the synced truth is `preferences.theme`.
- Apply with `.preferredColorScheme(choice == .system ? nil : (.light/.dark))`
  on the root window. Tokens are `Color`s backed by dynamic
  `UIColor { traits in }` (DesignSystem), so components never branch on the
  theme.
- `setChromeColor` → the check-in cover's status-bar style (§2.5); the page
  colours for launch are `--page` light `#FFFFFF`, dark `#131218`.

### 2.14 Route errors (`RouteError.jsx`)

There is no lazy chunk to fail on iOS. Keep one `ScreenErrorView` for a
screen whose model throws irrecoverably: in the shell a page titled
`Something went wrong` with an `Empty` (alert icon) `This page didn’t load`
/ `Your changes are kept. Reload to try again.` and `Reload` (re-create the
screen's model); in a flow, a `FocusScreen` with exit `Leave` (accessibility
`Leave this page`) and the same body. The root-level `RootError`
(`The app couldn’t start. Your changes are kept on this device. Reload to try
again.`) maps to a fatal-start view with `Reload` re-running boot.

`Your changes are kept` is said only to someone who can have changes here
(`RouteError.jsx#useChangesKept`): signed in, or, while the session
resolves, on a device that had a session (`hadSession()`). Signed out (a
public page) the text is `Reload to try again.` alone, and RootError's is
`The app couldn’t start. Reload to try again.` The web's offline branch
(`It opens when you’re back online.`, no Reload, a reload when the
connection returns) exists only for a code chunk that can't load offline;
it has no native counterpart.

### 2.15 Signed out: the public pages (D-22; `gate.js#signedOutView`, `nav.js#publicPageOf`, `PublicLayout.jsx`, `PublicBar.jsx`, `useSignedOut.js`, `nav.js#usePublicBack`)

**Ruling for iOS** (owner, 2026-10-20; 00 records it): the port follows
D-22. Signed out, a profile and its tabs, a tracker and its history, a
challenge and a check-in render read only with the `PublicBar`, nothing
that writes; every other address shows the sign-in, which returns there. On
iOS those pages are reached only by a link the app receives (universal
links, I-7), so they are built after the signed-in screens. 12 (a tracker)
and 13 (a profile, a challenge, a check-in) specify each page's signed-out
variant; this section owns the shared parts.

**The flag.** `EnvironmentValues.isSignedOut` (`@Entry var isSignedOut =
false`, `App/SignedOut.swift`), set by `AppRootView` to `auth.isReady &&
!auth.isAuthenticated` (03's `AuthSession`). False while the session
resolves. Never infer it from the store being `.idle` or from
`ownRecordsState` saying `.wait`: signed out both hold for good. Every public
screen, and the pieces it draws, reads it and drops what writes; behind
them 02's `noAccount` guard refuses every store mutation before any
optimistic change, so a stray control writes nothing and shows nothing.

**What an address draws** (TrackerKit, exact ports; `Util/Shell/GatePhase.swift`
and `Util/Routing/Paths.swift`):

```swift
public enum SignedOutView: Sendable, Equatable { case landing, createAccount, publicPage, signIn }
public enum PublicPage: String, Sendable, Equatable { case profile, tracker, challenge, activity, legal }
extension GatePhase { public static func signedOutView(_ path: String) -> SignedOutView }
extension RouteParser { public static func publicPageOf(_ path: String) -> PublicPage? }
```

`signedOutView`: drop the query and the hash; the path with its leading and
trailing slashes trimmed is `/` → `.landing`, `/create-account` →
`.createAccount`; else `publicPageOf` of the path as given (so `//profile/x`
is refused, as the router refuses it) non-nil → `.publicPage`; else
`.signIn` (`/sign-in` included). The phase stays `.signedOut` for all four.

`publicPageOf`: drop the query and the hash; strip one leading slash and any
trailing ones; split on `/`. Any empty segment, or any segment that doesn't
percent-decode, → nil (06's `parseRecordRoute` and `profileTab` do the
decoding and the tab rule). One segment whose decoded form, lower-cased, is
`privacy`, `terms` or `contact` → `.legal` (#168, `nav.js#LEGAL_PAGES`; this
test comes first). `challenge` or `activity` with exactly three segments
→ that page. `profile` with two segments → `.profile` unless the decoded
actor, lower-cased, is `edit`; with three → `.profile` when 06's
`profileTab(decoded)` knows the tab (`trackers`, `check-ins`, `badges`,
`followers`, `following`, the older `activity`, `checkins`, `people`; any
case), else nil; longer → `recordTarget`: a tracker → `.tracker` unless its
suffix is `log` (it opens the log sheet); a challenge → `.challenge`; an
entry → `.activity`; settings, a folder (an area's page stays behind the
sign-in, P8.4) or not found → nil. The `/space/…`
form is never public (a space read needs a session). Vectors (node at HEAD;
`signedOutView` beside each; the legal and area rows at `ddecb23`, from
`t1.mjs` and check-shell):

| Path | `publicPageOf` | `signedOutView` |
|---|---|---|
| `/` | nil | landing |
| `/create-account/` | nil | createAccount |
| `/sign-in`, `/profile`, `/profile/edit`, `/profile/Edit`, `/profile/%45dit` | nil | signIn |
| `/profile/mira.test`, `/profile/@mira.test/`, `/profile/did%3Aplc%3Amira`, `/profile/mira.test?ref=x#y` | profile | publicPage |
| `/profile/mira.test/badges`, `…/activity`, `…/followers` | profile | publicPage |
| `/profile/mira.test/zzz`, `/profile//mira`, `//profile/mira`, `/profile/%E0%A4%A` | nil | signIn |
| `/profile/mira.test/app.ethogram.number/abc`, `…/abc/history` | tracker | publicPage |
| `…/abc/log`, `…/abc/edit`, `/profile/mira.test/app.ethogram.folder/abc`, `/profile/mira.test/app.bsky.feed.post/abc` | nil | signIn |
| `/profile/mira.test/app.ethogram.challenge/abc`, `/challenge/did:plc:a/r1` | challenge | publicPage |
| `/profile/mira.test/app.ethogram.entry/abc`, `/activity/did:plc:a/r1` | activity | publicPage |
| `/challenge/did:plc:a`, `/check-in/ev`, `/check-ins`, `/trackers`, `/friends/groups?group=x`, `/space/did:plc:a/app.ethogram.group/x/did:plc:a/app.ethogram.number/abc` | nil | signIn |
| `/privacy`, `/terms`, `/contact`, `/Privacy`, `/TERMS`, `/%70rivacy`, `/privacy/`, `/contact/`, `/privacy?ref=x#y`, `/terms?ref=…` | legal | publicPage |
| `/privacy/x`, `/legal`, `//privacy`, `/privacy-policy` | nil | signIn |
| `/profile/me.test/app.ethogram.folder/abc` (an area's page, anyone's) | nil | signIn |

`AppRoute.isPublic` (app, `App/AppRoute.swift`) is the route-level form the
router asks: true for `.profile` (any tab), `.tracker(uri:, suffix: nil |
.history)` and `.challenge`/`.activity` of a public (non-space) URI; false
for `.area`. `.legal` has no `AppRoute`: the app never draws the legal pages
itself (§10.3), so a `.legal` address, signed in or out, presents the
Safari sheet over whatever the gate shows (signed out, the landing), and
`RouteParser.publicPageOf` keeps the case only so that a received link is
told apart from the sign-in's addresses. Signed
out, a mover asked for a route that isn't public (none should be: nothing
on a public page links to one, spec §6) pushes `SignInView` returning to
that route's path instead, as the web's gate shows the sign-in there.

**The frame** (`PublicLayout`, `App/PublicLayout.swift`). Signed out and not
booting, `AppRootView` draws `PublicLayout` instead of `AppShell`:
one `NavigationStack` rooted at the public route's screen, with no tab bar,
sidebar, running clock, sync words, account, unread badge or keyboard
shortcuts (`N` and `/` are the app shell's; no public screen registers a
`ShortcutLayer` binding). Focus after navigation follows §2.17; each public
page names its scene (§2.3: `Mira Okafor`, `Followers · Mira Okafor`, `Run`,
`100 km in November`, `Mira Okafor’s check-in`; 12, 13). The overlays that
need an account never open (§2.8). `ScreenErrorView` leaves out `Your
changes are kept` (§2.14).

**The bar** (`PublicBar`, `App/PublicBar.swift`): the way in, the one call
to act; no sentence (the brand leads to the landing, which says what the
app is).

- Phone (compact width): a bottom bar where the tab bar would be (the
  landing's foot, spec §4.1's flow foot), placed with `.scrollFoot` (10
  §6.5; the web's `<ScrollFoot as="nav" aria-label="Sign in or create an
  account">`, #176), so the page fades into it while it runs on under it:
  `Create an account` (secondary) and `Sign in` (primary) at the large size,
  in equal halves from 360 pt wide and stacked below that (`ViewThatFits`),
  in a container labelled `Sign in or create an account`
  (`.accessibilityElement(children: .contain)` with that label, the port
  of the `nav`). Toasts sit above it.
- iPad (regular width): a banner across the top (a `safeAreaInset(edge:
  .top)` with a hairline under it), at the page's 1120 pt measure: the
  brand (the mark and `AppInfo.name`) at the leading side as a button to the
  landing, and the pair at the medium size at the trailing side.
- Both buttons, and the brand, push onto the signed-out stack
  (`SignInView`, `CreateAccountView`, `LandingView`) carrying `from =
  AuthWords.returnPathFor(path + query)` (the page; `ref` and the OAuth
  trip's own params dropped). Never `auth.login` from the bar: there is no
  handle, and a host would mean a new account.

**The sign-in round trip.** `SignInView` and `CreateAccountView` hand `from`
to `auth.login(…, redirectPath:)`; 03 keeps it in the router across the
`ASWebAuthenticationSession` ("nothing round-trips"), and once signed in the
app opens `from` with its controls, through first run first for a new
account, which then ends on that page (§9.4). A sign-in that fails or is
cancelled stays on `SignInView` with its error words (§11.1); the web lands
on the landing's `/?error=` instead (spec §10.24 item 1), a gap the native
session doesn't have.

**Back on a cold visit** (`nav.js#usePublicBack(parent)`). `parent` is the
page's public parent `{ href, label }` (a tracker's or a check-in's owner:
`{ href: profilePath(did), label: "Profile" }`) or nil for the root of a
shared link (a profile, a challenge, a link whose handle no account has).
The web: pushed, Back pops (labelled `parent.label`, else `Back`); cold
with a parent, the parent replaces the page and is the visit's first page;
cold without one, on a phone `What is Ethogram?` (a text link with no
chevron to the landing, carrying `from`, so the landing's Sign in still
returns here), on desktop nothing (the bar's brand goes there). Never
Friends, Groups and challenges or Trackers: none of them is public. Native:
a received link to a tracker or a check-in builds the stack `[the owner's
profile, the page]`, so the system back button pops to the profile, with
the back title `Profile` (the profile screen's `backButtonTitle`, the web's
label); a public page pushed from another pops as usual; at the stack's
root (a profile, a challenge, an unknown handle) the leading toolbar item
is, on iPhone, `What is Ethogram?` (10's `BackLink` in its `link` form,
`BackTarget(label:, target:, link: true)`: a text link with no chevron that
pushes `LandingView`, `from` riding `RouteHints`), and on iPad nothing (the
banner's brand). A
challenge that can't be shown and a handle no account has offer the same
link in their card unless the toolbar already holds it (13).

**Booting** is unchanged: while the session resolves `isSignedOut` is false,
so a device with `hadSession()` gets the app's chrome around a boot shape
before the public page draws, and a device whose saved session the backend
then refuses shows that chrome first (spec §10.24).

### 2.16 Failed loads: `LoadErrorCenter` and `LoadRetry` (`state/loadErrorStore.js`, `hooks/useLoadRetry.js`, `hooks/useRetryFocus.js`)

One fact, one place: a failed first load (the store's `.error`: nothing on
this device to show) is said by the app's toast (`LoadErrorPrompt`, §2.10)
unless a screen draws its own "didn't load" card for it, and then by the
card alone, which announces itself (its `Empty` is live) since the toast
doesn't.

```swift
// App/LoadErrorCenter.swift (owner 11; injected by AppRootView)
@MainActor @Observable final class LoadErrorCenter {
    func cardShown(on page: AppRouter.PageOfPlace?) -> Bool     // that page's own failed-load card is up
    func register(on page: AppRouter.PageOfPlace? = nil)        // counted by page: a card on the page under this one,
    func unregister(on page: AppRouter.PageOfPlace? = nil)      // or in another place an iPad keeps drawn, doesn't count here
}

// App/LoadRetry.swift (owner 11; 12 and 13 use it too)
@MainActor @Observable final class LoadRetry {
    init(center: LoadErrorCenter, retry: @escaping @MainActor () async -> Void)   // default retry: store.refresh()
    private(set) var pressing: Bool = false
    private(set) var attempt: Int = 0            // retries that came back; key the card with .id(attempt)
    func isBusy(storeRetrying: Bool) -> Bool     // pressing || store.retrying
    func press()                                 // pressing = true; await retry() (errors swallowed); pressing = false; attempt += 1
    func cardShown(_ shown: Bool, on page: AppRouter.PageOfPlace? = nil, storeRetrying: Bool)   // registers with the center while shown || busy
}
```

Behaviour (`useLoadRetry`):

- The card registers while it shows and while its read runs again, so the
  toast stands aside for both.
- Try again is busy (busy label `Loading`) while pressed and while the
  store's own load runs again after a failed first load (02's
  `TrackerStore.retrying`: Try again pressed elsewhere, or the reconnect
  and foreground resyncs), so the card keeps its button and the button
  keeps focus.
- Focus (spec §8): a read that lands takes the card away, and VoiceOver
  focus goes to the card's target (default the screen's header; the log
  sheet's picker: its first row, else the sheet's title) rather than being
  lost; one that fails again leaves it on Try again (put back there if it
  was lost), and the card, keyed by `attempt`, is announced again.
- Offline a card offers no Try again (it could only fail; the reconnect
  resync loads the account) and says when it loads instead (each card's
  words: §3.3, §4.2, §5, §6, §7, §8.1).
- `useRetryFocus` (a Try again whose button goes when the read brings
  content back moves focus to `<main>`) is the same target rule; 12 and 13
  use it through `LoadRetry` or directly.
- `LoadRetry` users (the web's `useLoadRetry` callers at HEAD): Home, the
  check-in, its summary, the check-ins list and a check-in's setup, the log
  sheet's picker (this file); You, its level card's failed state and its
  settings rows, Achievements, Blocked accounts, Settings' not-loaded note
  and Agent access (13). A tracker's page and its settings use 12's
  `MissingRecordView` with its own Try again (`MissingRecord.jsx`'s
  `TryAgainButton`, busy while `store.retrying`) and, like Trackers and the
  board (12), a challenge's page and a group's own-unknown state (13), only
  register with `LoadErrorCenter` while their card shows (the web's
  `useLoadErrorCard`). 12 owns the shared `LoadNotice` card view.

### 2.17 Focus after navigation (`app/useRouteFocus.js`, `utils/mobileAutofocus.js`)

- **A push**: the system moves VoiceOver focus to the new screen. A screen
  that puts focus on a field itself (`@FocusState` in `onAppear`) keeps it,
  under the touch rule below.
- **Back** (a pop, the back swipe, Esc out of a flow, a cover's dismissal):
  focus returns to the control that opened the page you left (the row
  `Blocked accounts` on Settings, not the top of Settings), as a dialog does
  when it closes; if that control is gone (the row was deleted, a section
  collapsed), the screen's header. A page opened from the shell's chrome
  (the tab bar, the sidebar, a toast) has no opener on the page, so Back
  settles on the header. Port: `RouteFocus` (`App/RouteFocus.swift`,
  `@MainActor @Observable`) records, with each push, the opener's stable id
  (the route value or record URI the tapped row stands for; never a text
  field); the screen that comes back binds `@AccessibilityFocusState` to
  that id and sets it once its rows have drawn (the web looks for up to 20
  frames before settling on `<main>`).
- A query that changes in place (Trackers' `?group=folder`) is the same
  page: focus stays where it is.
- The check-in and its summary swap within one cover; the summary focuses
  the row of the card it reopened when it comes back (§5).
- **The touch rule** (`mobileAutofocus.js`; the DOM guard itself is not
  ported): on iPhone a text field never takes focus, raising the keyboard,
  merely because it appeared; only when a tap brought it into being (the
  note `Add a note` opens, the name field New board or Rename opens, the
  search Find people opens, the big number tapped to type it, the field of
  a condition Add a condition just made). A time or date picker isn't a
  keyboard field and may take focus (Add a time focuses the new time). With
  a hardware keyboard on iPad the web's desktop behaviour applies (a sheet's
  first field may take focus).

### 2.18 Motion between pages (spec §3.5, `app/pageTransition.js#transitionFor`)

10 owns the motion rules, the timings and the mapping of each kind (10
§5.5); the View Transitions API (`app/viewTransitions.js`) is not ported,
but for its launch reveal (`revealTransition`, #172), which is how the splash
gives way (§2.1a).
`AppRouter` applies the mapping: for a path a mover or a link hands it, it
asks TrackerKit `PageTransition.kind(from:to:action:me:)` (`Util/Routing/
PageTransition.swift`, owner 11; an exact port of `transitionFor` and
`sameScreen`, with `PLACE_PATHS` and `NEW_TRACKER_STEPS = ["", "details",
"goal", "who", "all"]`) which navigation to run:

```swift
public enum PageTransitionKind: String, Sendable, Equatable { case forward, back, tab, present, dismiss, stepForward, stepBack }
public enum NavAction: Sendable { case push, replace, pop }
public enum PageTransition {
    public static func sameScreen(_ from: String, _ to: String) -> Bool
    public static func kind(from: String?, to: String?, action: NavAction, me: RouteParser.Me?) -> PageTransitionKind?   // nil: the same screen
}
```

| Kind | When | Native (10 §5.5) |
|---|---|---|
| `forward` | a page further in (a tracker from Trackers, Settings from You), and one flow to another (the check-in to its summary) | a push on the tab's stack (iPad: the detail's); the summary comes in from the trailing edge within the one cover (§1.2) |
| `back` | `pop`; up to a page this one sits under (a tracker's `/history` to the tracker); a place's own page from deeper in the same place (its tab or sidebar item pressed again) | a pop (to the root for a place: pressing the current tab pops it to its root) |
| `tab` | another place's own page (the tab bar, the sidebar) | iPhone the `TabView`'s own switch; iPad the detail root's crossfade over `Motion.tab`; never a slide |
| `present` / `dismiss` | into / out of a flow | the `fullScreenCover`'s presentation / dismissal |
| `stepForward` / `stepBack` | New tracker's steps by path; first run's and Start something together's steps in state (`stepTransition`) | `AnyTransition.stepSlide` on the step's content keyed by `.id(step)` (12, 13; first run §9) |
| nil | the same screen: the same path, a query change, Trackers and Board, a profile's three views, one tracker's settings sections | no navigation: the screen changes its own parts (`sameScreen`) |

Rules: `sameScreen` compares paths without query or hash, trimmed; Trackers
and `/trackers/board` are one screen; a profile's views (none, `trackers`,
`check-ins`, `checkins`, `activity`, `badges`) of one actor are one screen,
its people lists are pages; two settings paths of one tracker are one
screen. Then: both New tracker steps → `stepForward` when the later step's
index is higher, else `stepBack`; into a flow → `present`; out of one →
`dismiss`; a place's own page → `tab` when `tabForPath` differs, else
`back`; `pop` → `back`; a path under the target (`a` starts with `b/`) →
`back`; else `forward`. Vectors (node at HEAD, me = `did:plc:me` /
`me.test`, the function as written): Trackers → your tracker push forward ·
back by pop · `/` → `/trackers` tab · your tracker's `/history` →
`/trackers` back · `/` → `/check-in/ev` present · `/check-in/ev` →
`/check-in/ev/done` (replace) forward · `/check-in/ev/done` → `/` dismiss ·
`/trackers/new` → `/trackers/new/details` stepForward · `/trackers/new/goal`
→ `/trackers/new/details` (pop) stepBack · `/trackers` → `/trackers/board`
nil · `/profile/mira.test` → `…/badges` (replace) nil · → `…/followers`
forward · a tracker's `/history` → the tracker (push) back · a tracker's
`/edit` → `/edit/goal` nil · `/settings` → `/profile` back. At `ddecb23`
(`t2.mjs`, the function unchanged; the area page and the legal paths are
ordinary paths to it): `/trackers?group=folder` → an area's permalink (push)
forward · the area → `/trackers?group=folder` (pop) back, and (push) back
too, since Trackers is the place's own page in the same tab · the area →
`/trackers` (replace) back · the area → a tracker (push) forward ·
`/settings` → `/privacy` forward · `/privacy` → `/terms` forward ·
`/privacy` → `/settings` (pop) back · `/` → `/privacy` forward. On iOS the
legal paths never navigate (§10.3), so only the area rows apply.

The tab bar, sidebar, running clock and toasts hold still (they sit outside
the stacks, toasts in their own window). Reduce Motion: the native push,
pop and cover follow the system's own settings; the app's own transitions
(the step slide, the iPad crossfade) run none.

### 2.19 Accepting the terms (`screens/terms/AcceptTerms.jsx`, `utils/terms.js`; D-40, C-311)

Every account is asked once for each version of the terms to accept them and
the privacy policy. The gate's `.terms` (§2.1) comes after `.deleting` and
before the store's load is waited for, so nothing of the account is asked
about first, and before first run.

- **When.** `Terms.isDue(accepted)`: `accepted` is the newest version this
  launch's own session check said the account had accepted
  (`AuthSession.termsAccepted`, from `/oauth/session`'s `terms`, 03 §2.2), 0
  for none. Not known (offline, a failed check, a server with nowhere to keep
  one) is nil, and never due: this is a record of agreement, not a lock.
  `Terms.version` and `policyDate` are this build's copies of
  `constants/legal.js`'s `TERMS_VERSION` and `POLICY_DATE`, held to them by
  `Fixtures/terms.json`: a version raised on the web is asked for here from
  the app's next release.
- **The page** (`AcceptTermsView`, in 11.1's `AuthFrame`, the whole window at
  any address): the title takes focus, the handle under it, then

  | | First time | After an earlier version |
  |---|---|---|
  | Title | `Terms and privacy` | `Updated terms and privacy` |
  | To read | `Ethogram has Terms of use and a Privacy policy. Please read them before you go on.` | `The Terms of use and the Privacy policy changed on January 4, 2027. Please read them before you go on.` |

  with each page's name its link, opening the legal page in the Safari sheet
  (§10.3) over the step. Then the public-record line with its globe (`What you
  track is saved as public records in your Atmosphere account, unless you keep
  it in a private space.`); where the server keeps addresses, `Ethogram keeps
  the email address your account host shares with it, to reach you about your
  account and about changes to these terms.`; and, where it keeps one for this
  account, a checkbox, off: `Also email me the newsletter: tips and news about
  Ethogram`.
- **Agreeing.** `By choosing Agree and continue, you agree to both, and
  confirm you’re 18 or older.` stands over the full-width `Agree and continue`
  (busy `Saving…`), and is its VoiceOver hint too.
  `AuthSession.acceptTerms(news:)` → `POST /account/terms` with the version,
  the policy's date and the tick, never for an account being deleted; its
  answer lets the gate through. Kept nothing: `That didn’t reach the server.
  Check your connection and try again.` or `That wasn’t saved. Try again.`,
  read out each time, and the step stays.
- **Sign out** is the one way out (the Accounts row's own section, §11.3).
- **Where the person was going** waits for it: an address opened at launch or
  meanwhile, and the places kept from last time (§2.8); a legal page's address
  opens over the step. Words: TrackerKit's `Terms.words`. Preview: `-terms due|accepted|fail`,
  `-email kept`.

### 2.20 The sheet behind the plus (`screens/add/AddSheet.jsx`, `utils/addSheet.js`; web D-72, C-335)

`AddSheetView`, presented by `OverlayHost` for `.add`, as tall as what is in it.
What a tile is, its order and every word are TrackerKit's `AddSheet`
(`Util/Trackers/AddSheet.swift`), held to the web's file by
`Fixtures/add-sheet.json`; spec §6 "The plus" is the contract.

- **`Log something`**, the title, over the tiles: four to a row (two at the
  accessibility sizes), a 60 pt square in the tracker's tint (20 pt corners) with
  its emoji, its name under it in two lines, the whole column its target.
  `AddSheet.tiles` leaves out projects, archived trackers, ones past the free
  limit, and ones another app or Apple Health fills in. Seven and `More`
  (`More trackers, or another day`), which opens the log sheet's picker.
- **The order** is the check-ins' then age (`HomeModel.inCheckinOrder`), what is
  settled for today last, held while the sheet is up.
- **The corner mark**: `+1`, a ring, play; filled, stop and the check. None: the
  press opens something.
- **A press closes the sheet, then acts** (`AddPress`): `.step` and `.done` log at
  once (`TrackerStore.logNow(_:)`, with a toast and its Undo: `Added 1 to
  Water, 6 glasses today`, `Stretch done`); `.start` and `.stop` its clock;
  `.sheet` the log sheet; `.library` its own sheet; `.open` its page. A yes
  already given is `.sheet`: nothing is unticked from here.
- **Undo** (`AddSheet.undo`) writes back what the day held before: a count's own
  step back, a No where there was one, else the day cleared of what this app
  wrote (`own: true`, D-59).
- **`Start something`**, a section under them, or the title with no tile: `New
  tracker`, `New challenge`, `New group` (where `spaces.supported`), `Invite
  friends`, two to a row. Invite friends is a `ShareLink` with the invite's words,
  over this sheet; a build that names no web app opens the invites page.

Preview: `-sheet add`, over any route.

---

## 3. Home (`screens/home`, `useHomeModel`, `utils/homeModel.js`)

### 3.1 Entry and purpose

Home tab root (`/`). The next check-in, what is still to come, today and
(iPad) this week, friends today and the challenge you're in. Everything is
derived by TrackerKit `HomeModel` (exact port of `utils/homeModel.js`) from
the store, this device's check-in settings (times, windows, Later, Let go)
and a minute clock. `HomeViewModel` (app) only binds: it reads
`store.checkins`, `store.checkinRecords`, `store.trackers`,
`store.entriesByTracker`, `store.status`, `store.loadedAt`, `CheckinDevice`
snapshot, `store.partsState` (02's `usePartsState`, P8.3: whether this
session has read the private parts, so a workout's private distance or a
goal over a private column waits rather than reads short), and a `now` that
updates once a minute (`TimelineView(.everyMinute)`
or a minute timer; also recompute on `scenePhase` active and on
`NSCalendarDayChanged`). It passes that `now`, with `cal` and `locale`
from the environment's `storeClock` (00 §3.8) and 07's units viewer, to
every `HomeModel` reader that takes them, by 05 §3.1's labels:
`rowReading` and `trackerSubtitle` take `now:`, `viewer:`, `cal:` and
`locale:` (a Books or Films row's year and the pace's day words read the
calendar and the locale). `partsState` rides in the model's base inputs to
`homeCheckins`, `soFarToday`, `newWeekReadings`, `todayTrackers` and
`weekLedger`, and the today rows' `trackerSubtitle` context. The model also
recomputes when the viewer's units change (P8.1: the web keys its memo on
`viewerSystem()|viewerDid()`; natively observe 07's units viewer, which the
store keeps current), so switching the Units setting redraws every figure.

```
home.now
home.checkins   = homeCheckins(config, deviceFor, records, trackers, entries, laterFor, letGo, remindersLive, now)
home.soFar      = soFarToday(…, pending: checkins.pending)
home.newWeek    = newWeekReadings(…)
home.today      = todayTrackers(…)            { todo, done, all }
home.ledger     = weekLedger(…, order: [hero, upcoming, others…].ids, pending, pendingWord, hrefFor)
home.counts     = { live, archived, projects, projectNames }
home.letGo(cu) -> undo closure
home.loadedBefore = store.loadedAt != nil || store.checkinsKnown
```

`remindersLive` (`hooks/useRemindersLive.js`, P6.18): can a reminder this
device switched on actually reach it? Only then may any words say `This
device will remind you` (`homeModel.remindsHere(checkin, device, live)` is
`live && device.remind == true && reminderEligibility(checkin, device) ==
.ok`). The web asks three things (push supported, this app's server set up,
notifications allowed). **The iOS rule:** reminders are local notifications
(§7.4, A5), so there is no server to ask and support is always there:
`remindersLive = flagged && ReminderCenter.permission() == .granted`
(`.authorized`, `.provisional` or `.ephemeral`; 03 §3.9), where `flagged` is
any check-in on this device with `remind == true`; with nothing flagged it is
false without asking. 05 §2.10 takes it as an input the app supplies:
`HomeViewModel` reads it (an `async` call to the app's `ReminderCenter`,
held as a stored `Bool`) on appear, on `scenePhase == .active` and after the
first toggle's authorization prompt (the web watches the permission), and
passes it to `HomeModel.homeCheckins(…, remindersLive:)`;
`CheckinSessionViewModel` does the same for the check-in's `none` state
(§4.2), asking only when that check-in's own `remind` is on. C-12 adds,
per check-in, that its requests are actually pending. Vectors (node):
`remindsHere` of a `times` check-in with a device time and `remind: true` is
true with `live` true, false with `live` false.

`loadedBefore`: this device has read the account (a load this session, or
the one the snapshot was saved after, which knows the check-ins record:
02's `checkinsKnown`).

### 3.2 Layout

**Phone (D1, D1b)**, one scrolling column (`ScrollView` + `LazyVStack(spacing:
12)`), top to bottom:

1. Header: kicker `dateLine(now)` (`Sunday 18 October`: weekday, day, month
   in the user's locale via `Date.FormatStyle().weekday(.wide).day().month(.wide)`),
   title `greetingFor(now)`: `Good morning` (before 12:00), `Good afternoon`
   (before 18:00), `Good evening`. Action on the right, since web D-72 the
   bell alone (the tab bar's plus logs, §2.20): a 44 pt round `--fill` icon button → `/notifications`, a dot badge
   while anything is unread, accessibility label `Notifications, {n} new` /
   `Notifications`).
   The title shrinks to fit beside the bell on a narrow phone (never
   below 26 pt; `.minimumScaleFactor`, one line).
2. The body for the special states (§3.3), or:
3. The check-in block (§3.4): catch-up cards, the hero (or the quiet
   upcoming / paused card), the other check-ins as rows.
4. If there is no hero: today's trackers (§3.5 `TodayTrackers`, sections
   `Still to log today`, `Logged today`); else `So far today`.
5. Only projects: the `Your projects` row. (The web replaced it on
   2027-01-01 with a state for every account that has trackers and none to
   log day by day, Books alone among them: `Your trackers` over the card
   `Nothing to log each day yet`. Not carried: 00, I-152.)
6. Mondays: `A new week`.
7. Before noon: the `Last night` card.
8. No check-ins at all: `Set up a check-in` text button.
9. The friends strip (when settled and not the offline-first state).

Spacing: the body starts 14 pt under the header; blocks 12 pt apart; two
sections in a row 4 pt; `A new week` 4 pt; `Last night` 6 pt; a first hero
6 pt from the top. Upright iPad in compact width (600–999 pt) keeps the phone
layout capped at 560 pt wide, centred with its header.

**iPad (DD1)**, header the same but `Log something` (outline) and the bell
(outline). Then two columns: main (the check-in block with the wide hero;
today's trackers in a `Card` when there is no hero; `Your projects`; `Last
night`; the **week ledger card**; `Set up a check-in`) and a rail labelled
`Friends and challenges` (the `Friends today` card; the challenge card).
iPad draws neither `So far today` nor `A new week` (the ledger carries the
week), and today's trackers show only when there is no hero **and** the
list is non-empty. The rail is drawn only once the account has loaded
(settled, not failed, not the offline-first state), as the phone strip is:
before that an empty follow list is "not read", not "nobody followed"; so
while loading, after a failed first load and offline before any load, the
main column spans the page (spec §10.5).

The h1 is the greeting, so the screen names itself `Home` (§2.3).

Pull to refresh: `.refreshable { await store.refresh() }` (native addition;
NET, no-op offline).

### 3.3 The states before the day

`status` from the store; evaluated in this order (only one shows; the
friends strip still shows under some):

| Condition | View | Copy |
|---|---|---|
| `status == .error` | `Empty` (alert icon, live; keyed by `LoadRetry.attempt`, §2.16) | title `Your trackers didn’t load`; online text `Check the connection and try again.`, action `Try again` (secondary, busy label `Loading`, busy while pressed and while `store.retrying`) → `store.refresh()`; offline text `They load when you’re back online.` and no action. While it shows the app's toast stands aside (`LoadErrorCenter`); when the load lands focus goes to the screen's header |
| `.loading`/`.idle` | skeleton (hero block 300 pt tall, radius 32 on phone; 200/30 on iPad; three skeleton rows) | label `Loading your day` |
| settled, no live trackers, nothing archived, `!home.loadedBefore`, offline | `Empty` (alert icon, live) | `Your trackers haven’t loaded yet` / `This device needs a connection once to load them. Then Home works offline.` |
| settled, no live trackers, some archived | `Empty` | title `Your tracker is archived` (1) / `Every tracker is archived`; text `Unarchive one to log it here again, or make a new one.`; action `See archived trackers` (secondary) → Trackers with the archived section expanded |
| settled, no live trackers | `Empty` (plus icon) | title `Nothing to track yet`; text `Make your first tracker. Then log it here in one tap, or let a check-in ask you about it.`; action `New tracker` (primary, plus icon) → New tracker cover |

The web shipped the p618 fix this way: the offline "haven't loaded" state
shows only when this device has never read the account
(`home.loadedBefore` false: no load this session and a snapshot that
doesn't know the check-ins record, i.e. one saved after a first load that
failed). A snapshot from a load is the account as it is, so an empty one is
`Nothing to track yet` (with `New tracker`, which works offline) or every
tracker archived.

### 3.4 The check-in block (`HomeCheckins.jsx`)

Inputs: `checkins = { hasCheckins, hero, upcoming, others, catchUps,
lastNight, pending, pendingAt, pendingWord, allPaused }`.

**Order:** catch-up cards → the lead (`hero`, or `upcoming` when it is today
and startable early) as a `CheckinHero` → else the quiet upcoming card → else
the paused card → the other check-ins as rows.

#### Catch-up cards (D1b: `CheckinCatchUp`)

One per leftover from last night (a times check-in left unfinished, or with
cards put off for Later), open until noon:

- On the tint of the first leftover tracker's label.
- Title: `One left from last night` / `{n} left from last night` (heading).
- Text: `{subject} {is|are} open until {noon|HH:MM}, and will be dated
  {Weekday}.` where subject is the names (≤3, `listWords`: `Water`, `Water
  and Run`, `Water, Run and Mood`) or the check-in's title (`Evening
  check-in`) past three; verb `is` for one name or past three, else `are`.
- Buttons: `Answer it now` (outlined, white) → `startCheckin(cu)` (opens the
  check-in cover with `start.rkey = cu.rkey` when it has one, else plain);
  `Let it go` (text) →
  `home.letGo(cu)`, which (Later case, `cu.reason == "later"`) takes the
  leftover's trackers off this device's Later list for that occurrence
  (`setLater(id, date, uri, false)` for each, or `clearLater(id, date)` when
  nothing else would remain), undo puts back the whole list as it was; or
  (unfinished case) remembers its key `{id}|{date}|{n}` in this device's
  let-go set (`setLetGo(key, true)`, undo `false`); then toast `Let {names} go` (≤3 names) or `Let last night’s
  {check-in name, lowercased} go` (info, 6 s) with `Undo` (restores Later /
  removes the let-go key).
  The web shipped the p618 fix as a word joiner (U+2060) after each hyphen
  of the lowered name, so `check-in` never breaks across lines in the toast:
  the string is `Let last night’s evening check-\u{2060}in go` (`check-in`
  when the occurrence has no name). Port it byte for byte. Vectors (node,
  `HomeCheckins.jsx#letGoWords` run as written): names `Water` → `Let Water
  go`; `Water, Run, Mood` → `Let Water, Run and Mood go`; four names on
  `Evening check-in` → `Let last night’s evening check-\u{2060}in go`; no name
  → `Let last night’s check-\u{2060}in go`.
- Focus: after Let it go, VoiceOver focus moves to the next catch-up's
  `Answer it now`, else the hero's Start, else the header; after Undo, back
  to the restored card's `Answer it now`.

#### The hero (`CheckinHero`, dark)

The one dark (`--checkin`) thing on Home; in dark theme the raised
`--checkin` grey. Props from the model:

| Field | Source |
|---|---|
| name (heading) | `{Name} check-in` (`checkinTitle`), `Your check-in` without a name |
| streak | `23-day streak` / `6-week streak` (`streakText`); a link to the last finished occurrence's summary (`openCheckinDone(id, rkey: streakRkey)`); 44 pt hit area; a small white dot before it |
| big line | by state, below |
| line | phone `d.line`, iPad `d.lineDesktop` |
| queue | `ol` of chips in ask order: a dot in the label's on-dark colour + the tracker's name; accessibility label `In the order it will ask` |
| Start | the white 60 pt `--checkin-on` button with an arrow; label by state |
| key hint | iPad, shortcuts on, keyboard attached: `or press [Space]` |

States and their words (from `describe()`; spec §5 CheckinHero):

| State | When | Big line | Line | Start |
|---|---|---|---|---|
| `due` | a times slot due, in progress, or a times slot with no time on this device (due all day), or within 60 min of its time | `{toGo} to go` | `Under a minute` / `About a minute` / `About {m} minutes` (`timeWords(progress.seconds)`, 20 s a card). iPad when within the hour: `About 2 minutes. It asks at 20:30, or start now.` | `Start`; in progress `Continue` |
| `catchup` | last night's occurrence (as the hero) | `One left from last night` / `{n} left from last night` | `Open until noon, and dated {Weekday}.` | `Answer it now` |
| `waiting` | a random moment has passed | `One is waiting` / `{n} are waiting` | `A moment came at {HH:MM}. {time words}.` | `Answer now` |
| `partial` (count) | a count check-in with slots left | `{done} of {total} today` / `this week` | `{time words}. Any time today.` / `this week.` | `Start` |
| `partial` (random, some done today) | | `{done} of {total} today` | `The next moment comes between {15:00} and {20:00}, or answer now.`; with a reminder on here: `This device reminds you next between {…} and {…}, or answer now.` | `Start` |
| `upcoming` (shown in the hero only when today and startable early) | | `Next at {HH:MM}` / `Later today` | `{n} tracker(s), {time words lowercased}. You can start it early.`; with a reminder: `… This device will remind you, or start it early.` | `Start now` |

Random upcoming lines (when the upcoming card is a random check-in): today
`The first moment comes between {from} and {to}, or answer now.` (reminder:
`This device reminds you between {from} and {to}, or answer now.`); another
day `Between {from} and {to}.` (reminder: `This device reminds you between
{from} and {to}.`). The stretch is the device window cut into `count` equal
parts (`randomStretch`), never the drawn moment.

Start: a plain hero (not a catch-up) opens `openCheckin(id)`; a catch-up
opens it with the occurrence's `rkey`. **Reminder wording** appears only
when this device really reminds: `remindsHere(checkin, device,
remindersLive)` (§3.1; iOS: permission granted and, per C-12, the check-in's
requests pending). The web shipped the p618 fix the same way (a flag left
on while permission went back to "ask" promises nothing). A due state
within the hour is `HomeModel.dueSoon` (§2.3), which the sidebar shares.

Layout: phone (D1) name + streak row, the big number (Gabarito 800, 48/50;
40/44 for `catchup` and `upcoming`), the line, the chips (wrapping, 32 pt
tall, 16 pt radius), Start full width (60 pt). iPad (DD1) the number (60/62;
48/50 for `catchup`, `upcoming` and `waiting`; one step smaller again when
the hero is narrow) and line on the left, chips 36 pt, Start (and the key hint) on the
right; when Start no longer fits beside the words (a long headline, a hero
narrower than ~520 pt) it wraps to its own full-width row (`ViewThatFits`).
Never leave one word alone on the line's last line (use
`.lineLimit(nil)` with balanced text when available).

A11y: the hero is a container (`.accessibilityElement(children: .contain)`)
whose label is the name and whose value is the big line; Start's label is its
visible text plus the check-in name when needed (`Start Evening check-in`);
the queue is read as a list.

#### Quiet cards

- **Upcoming on a later day, or not startable early**: a card row (`ListRow
  variant: card`, chevron) titled with the check-in's name, subtitle
  `{headline} · {n} tracker(s)` (`Tomorrow at 07:00 · 2 trackers`), → its
  setup (`openCheckinSetup(id)`).
- **Every check-in paused** (no lead, no upcoming, `allPaused`): `Check-ins
  are paused` / `Resume them in your check-ins` → Check-ins list.

#### Other check-ins (rows under the hero)

`List` labelled `Other check-ins` (on iPad inside a `Card`); each row: title
the check-in's name, subtitle its state words (`6 to go`, `Left from last
night`, `One is waiting`, `{n} are waiting`, `2 of 3 today`, `At 20:30 · 6 to
go`, `{n} trackers · start any time` for an anytime check-in), trailing a
`Start` pill (or its state label: `Continue`, `Answer it now`) when
startable, accessibility `{label} {name}`.

Space (hardware): starts the lead (hero, or the upcoming one today that can
start early).

### 3.5 Today's blocks (`HomeToday.jsx`)

#### `TodayTrackers` (no hero, or no check-ins at all: D-15)

- Trackers that are live and not projects, in check-in order then store
  order; an auto-tracked tracker shows only once it has something today
  (Books and Films too, D-31: a connected tracker, so only once a book
  finished or a film watched counts today; 05 §2.10.5 `todayTrackers`).
- Two `Section`s: `Still to log today` (nothing logged today) then `Logged
  today`; each a list of `TrackerRow`s; a section with no rows is not drawn.
  On iPad inside a `Card` (the web passes no `headingLevel` there, so the
  section headings stay level 2; level 3 would be the better outline, an
  allowed native improvement).
- **Steady split**: a row you pressed stays in the section it was in for
  this visit (until Home is opened again or the day changes), so logging
  never moves a row from under the finger or VoiceOver focus
  (`steadySplit(today, pins)`; pins keyed by URI, reset on day change).
- Row (`TrackerRow`): label-colour glyph (`RowIcon` + `TrackerGlyph`), name,
  subtitle `trackerSubtitle(…)` (the reading · `automatic` · `private space`
  or `off your profile`; on iPad the off-profile word is dropped when the
  ledger footnote already says it), tapping the row opens the tracker page.
  Readings (`rowReading`): a yes/no reads its streak (`13-day streak`) or
  `Done today` / `Not done today` / `Not done yet`; a clock with time today
  `1h 06m today`; a rating not given today `Not rated yet`; an amount with no
  reach target and nothing today `Last {71.4 kg} yesterday` / `Last {71.4 kg}
  on {Mon 12}` (`dayName`: short weekday + day of month) /
  `Nothing logged yet`; else the shared `trackerReading` (`0 of 20 km`
  zero-normalised: a leading `0.0… of ` becomes `0 of `). A connected
  tracker's reading drops a trailing ` · auto` before `automatic` is added.
  A measured amount (P8.1) prints in the viewer's units through 07's
  `figures.js` (`Last 71.4 kg yesterday`, imperial `Last 157.4 lb
  yesterday`). A workout (P8.5) reads its Trackers row's week, 05's
  `trackerPage.js#workoutRowWords` (zero-normalised as above): `27.5 km this
  week` (imperial `17.09 mi this week`; a swim `2,500 m` or `2,734 yd this
  week`), `17.3 of 40 km this week` under a weekly distance reach, `2 of 3
  runs this week` under a weekly streak, `3 runs this week` with the
  distance column off, `No runs yet` / `No rides yet` never logged, `27.5 km
  this week · off your profile` on an unlisted one, and `''` (no figure,
  never 0) while a private distance waits for the parts (check-home at
  `ddecb23`).
  **The pace** (P9.2, D-30; 05 §2.10.6 `trackerSubtitle`, over 05
  §2.5.14 `paceClause` and 04 §2.21's words): a goal that builds over
  time with a plan says its pace straight after the reading, before
  `automatic` and the visibility words, as Trackers' row says it.
  Vectors (check-home group `pace on Home’s rows: after the reading, as
  Trackers’ row says it (trackerSubtitle)`, L1102; now 17 Dec 2026 noon,
  `TZ=Europe/London`, en-US; Books: a total, 24 books from 1 Jan by 31
  Dec, 23 logged by 10 Dec): `23 of 24 books · on pace`; only the first
  nine logs `19 of 24 books · 3 books behind the pace`; on 5 Jan 2027,
  its date gone by, `23 of 24 books · past Dec 31, 2026` (the reading
  already printed "of 24 books", so the clause is the date alone); met
  `25 of 24 books`; no plan, or the plan's first day, `23 of 24 books`;
  unlisted `23 of 24 books · on pace · off your profile` (on iPad, with
  the ledger's footnote, `23 of 24 books · on pace`); Sketches, a journal
  counting 30 notes from 1 Nov by 31 Dec, `1 note this week · on pace`,
  without the 16th's note `0 notes this week · 1 note behind the pace`,
  and on 5 Jan 2027 `0 notes this week · 18 notes to go, past Dec 31,
  2026` (the row doesn't print the goal, so the clause names what is
  left). A form whose plan
  reads a private column says nothing until the parts are read, and
  nothing where they can't be (`0 sessions this week`), then `0 sessions
  this week · 476 reps behind the pace` (L1118). The pace is never a
  colour (spec §7).
  **Books and Films** (P10, D-31; 05 §2.10.6, 14 §2.7): with no goal the
  row reads the year (`2 books this year`, `Nothing watched yet`; 14's
  `Library.libraryRowWords`) and never says `automatic` (`2 books this
  year`, unlisted `2 books this year · off your profile`; check-library
  group `the row, the tile and the one tap read as the head does: this
  year, by hand`, L360, which pins Los Angeles; the bench asserts the
  unlisted line on Trackers' row, `boardTiles.js#rowReading`, and
  `homeModel.js#trackerSubtitle` gives the same words, computed in both
  zones); with a goal they read as any connected number tracker, less
  `automatic`.
- The one-tap action (`oneTapFor`; TrackerKit
  `OneTap.action(for:entries:running:now:cal:)`, 05 §2.17, called with the
  model's minute `now` and the `storeClock`'s `cal` of §3.1, which give
  today's day key; binding `OneTapAction` app):

| Tracker | Visible | Accessibility | Does |
|---|---|---|---|
| number · yes/no | a check glyph, toggle (pressed when done) | `{name} done today` always (P7.3: one name, `.isToggle` with `.isSelected` when done says the state: "Stretch done today, toggle button, selected") | `tapToggle(t, entries)` (haptic) |
| number · count | `+1` (plus glyph) or `+{step}` | `Add {step} to {name}` | `stepCounter(t, step)` (the only tap path; serialised) |
| number · amount/rating | `Log` | `Log {name}` | `openLogSheet(uri)` |
| time, not running here | play glyph + `Start` (wide) | `Start the clock on {name}` | `startClockWithToast(t)` (starts in the last session's category; if another clock ran, toast `Logged {1h 06m} of {Other}. {Name} is running now.`) |
| time, running here | stop glyph + `Stop` (wide, solid) | `Stop the clock on {name}` | `stopClock()`, then toast `Logged {formatDurationPadded(secs)} of {name}` (success, 2.5 s); busy while stopping |
| list, dataset | `Log` | `Log {name}` | `openLogSheet(uri)` |
| game, project | `Open` | `Open {name}` | open the tracker page; it is the row's own link again, so the row is one stop for VoiceOver and the keyboard, not two |
| number · Books (D-31) | `Add` | `Add a book to {name}` | `openLibrarySheet(uri)` (§2.8): the book sheet, 14 |
| number · Films (D-31) | `Log` | `Log a film in {name}` | `openLibrarySheet(uri)`: the film sheet, 14 |
| archived; connected (not Books or Films) | no action | | |

  `{name}` is the tracker's name, or `this tracker` when it has none.
  Books and Films are connected trackers, yet take a tap: their records
  are written through their own sheet, never logged by hand (14). Vectors
  (check-library L360 group, L381 to L386): Books → `Add`, `Add a book to
  Books`; Films → `Log`, `Log a film in Films`; an archived Books tracker
  → none; another app's collection counted on its own → none.

  Pressing pins the row (steady split) before acting.
- Trackers in a space among them: a `PrivacyNote(kind: .space)` after the
  list: `{Name} is in a private space.` / `{A and B} are in private spaces.`
  / `{n} of these are in private spaces.` followed by the not-encrypted
  sentence (`SpaceCopy.notEncrypted`, one constant; D-8 decided 2026-10-20:
  `A space limits who can ask for the data. It isn’t encrypted: the server
  that hosts your account, and any app you sign in to, can still read it.`).

#### `SoFarToday` (D1, when a hero exists)

Section `So far today`, rows (32 pt RowIcon + name + value at the right):
what was logged today, in check-in order then the rest, leaving out what a
check-in still asks (`pending`), projects and archived trackers. Value
(`dayWords` + time of the last stamp): `Done · 07:12`, `71.4 kg · 07:05`
(a measured amount in the viewer's units: imperial `157.4 lb · 07:05`),
`1h 06m` (time: no clock), `A note` / `3 notes · 18:40`, `Done · 07:00`
(dataset), `{n} played · …` (game), a rating's word (`Good · 21:02`),
`Not done · 08:10`. A workout (P8.5) reads the distance its rows that day
carry, summed, in the viewer's units: `10.2 km · 07:40`, two rows `15.2 km`,
imperial `6.34 mi`; `Done` when no row carries one, the column is off, or
the distance is private and the parts aren't read yet (`dayWords(…,
partsState:)`: never a figure short of what was logged; check-home at
`ddecb23`). Rows are static (no tap) as D1 draws.

#### `NewWeek` (Mondays, D1b)

Section `A new week`, same row style: trackers with a weekly goal, value
`0 of 20 km · last week 20.0`, `0 of 3 · last week 3`, `0m of 2h · last
week 1h 30m`. A measured amount reads in the viewer's units at its
dimension's places: `0 of 20 km · last week 20.00`, imperial `0 of 12.43
mi · last week 12.43`. A workout (P8.5) reads its row's week (05's
`trackerPage.js#workoutWeek` for this week and last): a weekly distance
reach `0 of 40 km · last week 27.5`, a weekly streak counts its rows `0 of 3
· last week 4`; nothing while a private distance waits for the parts
(check-home at `ddecb23`).

#### `LastNight` (before noon, D1b)

A card row titled `Last night`, subtitle `{Evening check-in} · {n} answered ·
{21:14}`, → that occurrence's summary (`openCheckinDone(id, rkey:)`). Shown
only before 12:00, for yesterday's newest finished occurrence (by
`finishedAt`) of a check-in that still exists, when it finished at or after
17:00 (`EVENING_FROM`, compared as minutes of the local day).

#### `ProjectsOnly`

When every live tracker is a project: card row `Your project` / `Your
projects`, subtitle `{names (≤3) or "n projects"} · on Trackers` → Trackers.

#### `SetUpCheckin`

No check-ins at all: a text button `Set up a check-in` with a chevron →
`openCheckinSetup("new")`; on phone aligned with the 22 pt headings.

### 3.6 Friends (`HomeFriends.jsx`, `useHomeFriends`)

Data: the Following feed (AppView, `FeedService.loadFollowingFeed`, only when
Supabase is configured and you follow someone), filtered to today
(`friendsToday`: people you follow who logged today, latest first; your own
and backfilled items left out; `what` = each tracker once with its figure for
an amount or a time: `Run 8.4 km, Water, Meditate`; never a score). A
friend's measured amount prints in your units, whatever theirs (D-25); a
friend's workout prints the distance its public columns carry, summed, in
your units (`Pool swims 1,500 m`, imperial `Pool swims 1,640 yd`; a distance
off their profile or private: the name only, `Pool swims`; 08's
`fieldPrivacy.js#broadcastFields`; check-home at `ddecb23`).
`useHomeFriends` returns `{ people, configured, following, loading, online,
live, failed, retry }`: `configured` and `live` now come from the app's one
AppView signal (`hooks/useFriendsAppView`; 13's `AppViewTrust`): `live`
latches true for the session once any read (Home's Following read, or the
Friends screens') came back with rows, and Home's read with rows calls
`AppViewTrust.markLive()`.
`failed`: the read didn't come back; `retry` reads again. Coming back online
reads again (a read made offline came back empty or failed).

`friendsQuiet({ configured, following, loading, people, online, live,
failed })` (exact copy; rows already read stay shown offline, while a read
runs again and after one that failed, as the challenge card keeps its
standings), first that applies:

| Condition | Words |
|---|---|
| AppView not configured | `Friends’ check-ins are coming online.` |
| following nobody | `Follow people to see their check-ins here.` |
| any people | `''` (the rows) |
| offline | `Friends’ check-ins load when you’re online.` |
| loading | nil (skeletons) |
| the read failed | `Friends’ check-ins didn’t load just now.` (`FRIENDS_FAILED`, drawn with the alert icon) |
| nobody today, `live` | `No one you follow has checked in today.` |
| nobody today, not yet `live` | `Friends’ check-ins are coming online.` |

Vectors (node at HEAD, configured, following 2, unless said): not
configured → coming online · following nobody → follow people · people
offline → `''` · people with `failed` → `''` · offline → load when you're
online · loading → nil · failed → didn't load just now (also when `live`) ·
empty and `live` → no one checked in · empty, not `live` → coming online.

- **Phone strip** (D1, under the day; drawn only once the account has
  loaded, §3.2): a 56 pt card row with an avatar stack (initials on
  `--avatar`, never coloured) and `3 people checked in today` / `1 person
  checked in today` (`friendsCountText`), → Friends; with no rows the quiet
  words as the row's title (the failed words with the 16 pt alert icon
  before them), → Friends; nothing while loading.
- **iPad card** `Friends today` with action `See all` (→ Friends): loading
  `Loading friends` (two skeleton rows); the quiet line; or up to five rows:
  avatar (36), name, `what` on one line truncated with an ellipsis (the
  accessibility label reads it whole), the time (`20:12`) at the right, →
  their profile. A failed read is one ink line with the alert icon,
  `Friends’ check-ins didn’t load just now.`, and a text `Try again` (small,
  busy label `Loading`) → `retry()`. The line and its button stay (busy)
  while the read runs again, so focus stays on it, and on it again if that
  read fails too; one that comes back takes the line away and VoiceOver
  focus goes to the first person's row, else to `See all`.

### 3.7 The week ledger (iPad, DD1; `weekLedger`)

A `Card` titled `This week` with action `All trackers` (→ Trackers),
containing the `Ledger` (DesignSystem; a real grid, `Grid` with
`GridRow`s, horizontally scrollable when it doesn't fit; label `This week,
scrolls sideways` on the scroller when it overflows).

- Caption (accessibility only): `{Every tracker | Your trackers outside
  spaces}, Monday to Sunday` + `, grouped by check-in` only when there is
  more than one group or any check-in exists (the second form when a live,
  non-project tracker in a space was left out). While a Focus shows one area
  (21 §12) it begins `This area’s trackers` or `This area’s trackers outside
  spaces`.
- Columns: `Mon 12` … `Sat 17`, `Today` (`aria-current=date` → `.isSelected`
  on the today header), then `This week`.
- Groups: one per check-in in the order they come up (`Evening check-in`,
  `Morning check-in`), then `Not in a check-in` (that title only when a
  check-in group precedes it; alone the rest group is untitled); each
  tracker once, in the first group that asks it; projects, archived and
  space trackers left out. `order` is `[hero, upcoming, others…]` ids, then
  the remaining check-ins in config order.
- Cells (32 pt, radius 10): `value` (the figure on the tint), `done` (check;
  hidden `Done`), `nothing` (empty outline; hidden `Nothing`/`Not done`),
  `note` (note glyph; hidden `A note`), `pending` (dashed outline; hidden
  `Still to come tonight` / `today`), `partial` (today's figure, dashed;
  hidden `, so far`), `future` (blank; hidden `Not yet` / `Nothing yet`).
- Row heads: the label dot + name (an off-profile eye-slash after it) as a
  button to the tracker page.
- This week column (`weekFigure`): `4 days at 8`, `5-day streak`, `Average
  3.3`, `14.1 of 20 km`, `2 of 3`, `2 notes`, `−0.4 kg`, `4h 31m`. A
  measured amount in the viewer's units (`14.10 of 20 km`, imperial `8.76 of
  12.43 mi`; a daily target drops the unit the summary printed, `7 days at
  70`, imperial `7 days at 154.3`). A workout (05's `kept.js`): its cells
  `Done` and `Done, 2 runs`, the column `4 runs` (`1 ride`) or, under a
  weekly streak, its rows counted `4 of 3`, as its row counts them
  (check-home at `ddecb23`).
- Footnote (`PrivacyNote` eye-slash or globe): `{visibilitySentence}
  {Dashed days are still to come tonight.}` e.g. `Mood is off your profile.
  The rest is public. Dashed days are still to come tonight.`; `All of these
  are public.`; `All of these are off your profile.`
- Column widths: wide set (min 620, name 132, summary 118) when the card is
  ≥680 pt wide, else tight (572/112/100). Row-name targets: the web keeps
  them at DD1's 37 px pitch by an owner decision (2026-10-20, spec §10.12:
  the ledger is a desktop list read with a pointer, and 44 px would put
  12 px between rows). On iPad touch is the first input, so the port keeps
  44 pt targets (`.contentShape` taller than the drawn row, the drawn pitch
  unchanged); a native deviation the owner should confirm (open question).
- Hidden when empty (`ledger.empty`).

### 3.8 The challenge card (iPad rail, `HomeChallenge.jsx`)

Shown, once the account has loaded (§3.2), when you joined an active
challenge: `useJoinedChallenge(now)` (`pickChallenge` over every
participation: active ones you're in, ending soonest). Active is by the
challenge's days (#177): the hook passes 06's `Groups.phaseOf(v, now:,
cal:)` as `lifecycleOf` (05 §2.10.9). A
challenge's days are stored as local noon (`groups.dayIso`), so its last
day runs all day, where comparing instants would end it at noon. Vectors
(check-home group `the challenge card: its last day runs all day, and its
pace names the target`, L1159; `TZ=Europe/London`): a challenge from 1 to
17 Dec at 20:30 on 17 Dec is `active` by `phaseOf`; of that one and one running to 31 Dec, the rail
picks the one ending today, the soonest. Yours come from the
store; the rest are read as a challenge's page reads them (13's
`SocialCaches.remoteChallenges.readChallenge`): a public one off its owner's
PDS, kept on this device so it still counts offline; one in a group space
across the group's members, so group challenges count too (they were left
out before). The board is the challenge page's (`useChallengeBoard`): a
group's scored from its members' repos, a public one from the AppView.

- Head (a button to the challenge): `RowIcon` in the challenge's colour with
  its glyph; `h2` name (`Challenge` fallback); meta `{Group challenge |
  Public challenge | Challenge} · {13 days left}` (06's
  `Groups.whenWords(v, now:, cal:)`, as Groups' row and Friends' strip say
  it; the web's `homeModel.js#challengeMeta`).
- Standings (`Standings compact`, label `Standings`): the board's ranked
  rows (ties share a rank), the top three, your row swapped in as third
  when you're lower; names `You` / the member's name / `A member`; values by
  `groups.fmtFor`; a board of days (a streak, or `measure == days`) reads
  each figure with a hidden ` day` / ` days` after it and no unit; bars by
  fraction of the best (inverted for lower-is-better). Shown when there is
  more than one row (a space board: any row). A measured challenge (P8.1)
  reads in the viewer's units: `fmt` and `unit` come from 06's
  `challengeView.js#readingFormat(challenge, status)` (replacing
  `valueFormatter`); the unit is nil on a streak, else `readingFormat`'s, else
  06's `groups.js#challengeUnit` when `challengeMeasured`, else the status's
  or the template's free-text unit.
- **Nothing ranked yet** on a board that is read (a group's; a public one
  when the AppView can measure it): while it is read, two skeleton rows
  labelled `Loading the standings` and no note yet; offline, the note `The
  standings load when you’re online.`; a read that didn't come back, one ink
  line with the alert icon, `The standings didn’t load just now.`, and a
  text `Try again` (small) that remounts the card so its reads start afresh.
  After Try again VoiceOver focus waits on the card's head, and comes back
  to Try again if the read fails again. Coming back online with nothing
  ranked reads the board again (one already showing stays).
- Otherwise, when you have a figure: `You {47.6 km}` on the label tint (a
  streak reads days: `You {5 days}`). **Stopped** (P8.3): when what your
  tracker counts went private (a column or total made private), 06's
  `challenge.js#challengeStoppedWords(status, trackerName)` is non-empty;
  then there is no `You` figure, and those words take the place of the
  check-in line in the note: `{Label} is private now, so {Ride} doesn’t
  count here.`, naming the column or total that went private by its label
  (else its key): `Heart rate is private now, so Ride doesn’t count here.`;
  `…so your tracker doesn’t count here.` without a tracker name; `What it
  counts is private now, …` only when the status carries neither a label
  nor a key (check-groups and check-social-models at `ddecb23`).
- Note line, its parts joined by a space, nothing while the board loads:
  the gap in ranks, else the waiting words; then your pace; then the
  stopped words, else, when
  tonight's or today's check-in asks the counted tracker, `{Tonight|Today}’s
  check-in asks for {Run}, and it counts.` (the tracker's name as typed,
  `it` without one). The gap is `HomeModel.rankLine(_:_:fmt:unit:)` (05)
  over the ranked rows, now 06's `Groups.gapWords` with a full stop, the same words the
  challenge's page says, so the two never disagree; on a board of days its
  `fmt` is `daysFmt` (`1 day`, `5 days`) and no unit. Waiting words, public
  boards only: `Standings come online soon.` (the AppView can't measure it,
  or answered empty before it is known to be live) · `Nobody else has logged
  anything for it yet.` (it answered empty, the AppView live).
  Vectors (node at HEAD, a reach goal in km, `fmt` one decimal): you 3rd
  behind 58.3 and 52.0 with 47.6 → `4.4 km to 2nd.` · you 1st, 58.3 over 52.0
  → `6.3 km ahead of 2nd.` · a 1st you share with one other →
  `Level with 1st.` · a shared 1st with a 3rd at 40 → `10.0 km ahead of 3rd.`
  · a time board (no unit after the figure) 1800 s behind 3600 →
  `30m to 1st.` · a streak board 5 days behind 6 → `1 day to 1st.`
- **Your pace** (P9.2, D-30; #177): a total or a count counting up to a
  target says your pace after the gap, naming the target:
  `ChallengeReadings.paceLine(v, status:, lifecycle:, now:, withTarget:
  true, cal:, locale:, viewer:)` (06 §2.25, §3.6; its words are 04
  §2.21.10's `GoalPace.challengePaceWords`), with the phase from
  `Groups.phaseOf` passed as the lifecycle,
  `ChallengeLifecycle(Groups.phaseOf(v, now:, cal:))` (06 §3.7: case for
  case, never failing; the web's `paceLine(v, status, phaseOf(v, now),
  now, { withTarget: true })`, `HomeChallenge.jsx` line 153). Nothing
  (`''`) on a stopped challenge, a board of days (a
  streak, or `measure == days`), one not running, one coming down, or one
  met. Vectors (check-home L1159, its own `December runs`: a running
  workout challenge counting 20 runs; `TZ=Europe/London`, en-US): on its last day, 17 Dec at 20:30,
  with 15 → `Behind the pace, 5 runs today reaches 20 runs.` (read as
  ended it would say nothing); the challenge to 31 Dec at noon on 17 Dec,
  5 runs → `Behind the pace, 1 run a day reaches 20 runs.`, 12 → `On
  pace, 21 runs at this rate.` (the projection floored to whole runs),
  20 → nothing. The page's own line, without the target, is 13 §7.4's
  (`Behind the pace, 1 run a day gets you there.`).
- A space challenge: `PrivacyNote(kind: .space)` `These standings are in a
  private space.` + the not-encrypted sentence, unless today's list already
  showed it.

The p618 fixes (the gap from the board's own ranking, a loading state, the
offline words and the re-read on reconnect, a failed read said with Try
again) shipped as above.

### 3.9 Home accessibility and native idioms

- One heading level 1 (the greeting); sections level 2; cards in the rail
  level 2/3.
- Each `TrackerRow` is two elements: the open target (name + subtitle, a
  button with `.isLink` semantics) and the action (`.isToggle` +
  `.isSelected` for yes/no).
- Haptics on one-tap writes come from the store (`tapToggle`, `stepCounter`
  call `Haptics.tap()`), respecting the preference.
- **Widgets** (native addition, Widget extension): `NextCheckinWidget`
  (small/medium/lock screen) showing the hero's name, big line and a Start
  button (deep link `/check-in/{id}`), timeline entries at each upcoming
  slot; reads a shared App Group snapshot TrackerKit writes after each
  `load()`/write. `ControlWidget` "Start check-in" for Control Center and the
  Action button. Owned with the App Intents file.

---

## 4. The check-in (`screens/checkin/Checkin.jsx`, `CardInput.jsx`, `WorkoutForm.jsx`, `NoteSheet.jsx`, `useCheckinFlow.js`, `utils/checkinFlow.js`)

### 4.1 Entry

`FlowRoute.checkin(id, start)` as a full-screen cover (`FocusScreen surface:
.checkin`). Opened from: the Home hero / rows / catch-up cards, the sidebar's
next check-in, a reminder notification, a widget, Siri/Shortcuts
(`StartCheckinIntent`), first run's `First check-in`, the summary's
`Carry on` / a row (change an answer) / Undo, and a deep link
`/check-in/{id}`.

On appear: hold celebrations (`CelebrationCenter.hold()`, released on
dismiss or when the summary shows) so a goal or level toast never lands on
the card's foot; held composer payloads wait (§2.8).

`CheckinSession` (`@MainActor @Observable`, app) owns a TrackerKit
`CheckinFlowEngine` (pure state machine, port of `useCheckinFlow`; §4.7) and
performs its effects against the store.

Exit `Leave` (accessibility `Leave the check-in. Answers so far are saved`):
if the flow was opened from the summary (`start.from == .summary`) it goes
back to the summary of `start.rkey`, naming the card it reopened so the
summary puts VoiceOver focus back on that card's row (§5); else it
dismisses the cover. Leaving writes nothing (the occurrence stays without
`finishedAt`). The screen names itself `{Evening check-in}` (§2.3): its h1
is the card's question.

### 4.2 Before the first card (`NotAsking`)

One `FocusScreen` (on the check-in's dark surface) for every phase, loading,
the cards and the states with nothing to ask, so the focus the cover gave it
on arrival stays when the occurrence opens: only its content changes. Every
state is drawn on the check-in's page in its colours (a primary is the white
`--checkin-on` button, a secondary a `--checkin-chip` button), as its boot
screen is, so one that can't open never flips to a light page (spec §10.5).

The engine's `phase`:

| Phase | View | Copy |
|---|---|---|
| `loading` (waits for this session's first load, or 8 s, or offline; also `ready` while there is no current card yet) | the check-in surface, title the check-in's name, a skeleton card in `--checkin-raised` (on phone at the card's own insets and size, at least 560 pt tall) | `Opening {evening check-in}` (the whole name lowercased; accessibility) |
| `unloaded` (the first load failed with nothing on this device: `store.status == .error` while loading; live) | `Empty` (alert icon), keyed by `LoadRetry.attempt` (§2.16) | `Your trackers didn’t load` / `Check the connection and try again.` (offline `They load when you’re back online.`) / online `Try again` (primary, busy `Loading`; `retry()` reads again) + `Home` (secondary; primary when offline, the only action) |
| `unread` (no such check-in in a check-ins record this device couldn't read: `!store.checkinsKnown`; live) | same | `Your check-ins haven’t loaded yet` / `This device couldn’t read them just now.` (offline `You’re offline, so this device can’t read them yet.`) / the same `Try again` + `Home` |
| `missing` (only once the record was read: `checkinsKnown`) | `Empty` (plain) | `This check-in isn’t here` / `It may have been deleted.` / `See your check-ins` → Check-ins list |
| `empty` | | `Nothing to ask in this check-in` / `Its trackers are archived, auto-tracked or gone. Choose what it asks in its settings.` / `Change what it asks` → its setup |
| `none`, paused | | `This check-in is paused` / `It won’t ask until you resume it.` / `Open its settings` |
| `none` | | `Nothing to ask right now` + `Everything it asks is logged today.` (logged) / `There’s nothing more to ask today.` (no next) / `It asks next at {HH:MM}{ tomorrow | on {Weekday}}.{ This device will remind you.}` (the reminder words only when `remindsHere(checkin, device, remindersLive)`, §3.1) + `Home` → dismiss to Home |
| `lost` (the server refused the occurrence for good and the store undid it) | alert icon, not live | `This check-in couldn’t be saved` / `Try again, or leave and come back to it later.` / `Try again` → `retry()`. The store's toast says it couldn't be saved and is what VoiceOver hears, so the card only says what to do. When the phase turns `lost` with focus nowhere (the card that had it went), focus goes to `Try again`; pressing it moves focus to the screen while it opens afresh |
| `summary` | (no view) | the engine asks to show today's summary |

`unloaded` and `unread` register with `LoadErrorCenter` (the app's toast
stands aside), and their Try again stays busy while the account loads again;
once a load lands the engine opens the occurrence (`unread` → `loading` as
soon as `checkinsKnown` or the check-in appears) and focus waits on the
screen. `missing`/`empty` re-resolve when a later load lands (`settledAt`
changes). The p618 fix (a failed first load no longer leaves skeletons for
ever) shipped as `unloaded`.

The heading (`h1`, accessibility only) is the check-in's name: `Evening
check-in` (`useCheckinName`: `{name or "Your"} check-in`, or `Check-in` when
unknown).

### 4.3 Layout of the flow

**Phone (D2, D2b, D2c, DD2-phone):**

1. FocusBar: X, `Progress` (one segment per card in the sequence: done
   white, the current one the label's on-dark colour, to come
   `--checkin-track`; 5 pt), `3 of 6`.
2. Sync line (if any).
3. **Undo strip row**: always present (reserve the row only when there is
   something to show, but keep the status announcer mounted); 48 pt strip on
   `--checkin-strip`: a check, `{Name}: {words}` (`Mood: Good`, `Run: 5.9
   km`, `Strength: same as Thursday`, `Run: no run today`, `Garden log: saved
   for later`, a workout `Running: 10.2 km · 52:10 · 5:07 /km` or `Running: 2
   runs`), then `Undo` and `Add a note` text buttons (accessibility
   `Undo Mood`, `Add a note to Mood`). Long readings wrap.
4. **The card** filling the remaining height, the next card's colour peeking
   16 pt behind it at the bottom (`peekColor` = next asked tracker's label).
5. The foot hint under the card (phone only): amount `Drag the number, or tap
   it to type`; a form card with more than one row: a workout (P8.5) `Each
   {noun} is saved on its own` (`Each run is saved on its own`), a form of
   lifts (04's `isLiftForm`: its fields include a `sets` or `reps` key, and
   it is not a workout) `Each lift is saved as its own row`, any other form
   `Each row is saved on its own`.

**iPad (DD2):** the FocusBar with `Leave` + `Esc`, the progress (6 pt) and
`3 of 6` centred, the check-in's name on the right; the undo strip as a 44 pt
centred pill; then three columns: **queue** (240 pt, `CheckinQueue`), **card**
(the card's own width, ~640 pt, centred), **context** (240 pt,
`CheckinPanel`s, hidden when there are none); under it the **keys line**
(when shortcuts are on and a keyboard is attached). Narrower than the three
columns need, hide the side columns first.

Card transitions: the next card slides in from the trailing edge over 220 ms
ease-out (`.transition(.asymmetric(insertion: .move(edge: .trailing),
removal: .move(edge: .leading)))` keyed by `"{uri}:{status}"`); Back reverses
it; Reduce Motion → 120 ms opacity. Optional native accelerator: a
right-swipe on the card = Back, a left-swipe = Later (with matching
`accessibilityAction`s; never the only way).

### 4.4 The card (`CheckinCard`) and what each kind asks

Card anatomy (the label's solid, 36 pt radius, `--shadow-card`, on-solid
text; `data-surface=solid`):

- Header: a 44 pt wash circle with the tracker's glyph (`TrackerGlyph`
  with the card kind), the tracker's name, and on the right either the
  **Off your profile** pill (eye-slash + `Off your profile`) when
  `visibility != public`, or the **meta** (`cardMeta`), e.g. `This week:
  14.1 of 20 km`, `Goal 8 km`, `Goal 8 a day`, `5-day streak` (yes/no, >1),
  `2 of 3 this week` (a form with a weekly streak goal), `Last note
  yesterday` / `Last note Thursday` (note/choice), `3 of 7 steps` (project).
  A measured amount (P8.1) reads in the viewer's units at its dimension's
  places: `This week: 14.10 of 20 km` (imperial `This week: 8.76 of 12.43
  mi`), `Goal 5 km`. A workout with a weekly distance reach (P8.5; 09's
  `weeklyDistanceGoal`) reads the week before the card's day: `This week:
  17.3 of 20 km` (a swim `This week: 3,500 of 5,000 m`, imperial `This
  week: 10.75 of 12.43 mi`); none while the distance column is private (its
  values may sit in parts not read yet). Vectors: check-checkin-flow at
  `ddecb23`.
  **The pace** (P9.2, D-30; 04 §2.2.6 `cardMeta(_:kind:entries:date:
  partsState:)`, over 05 §2.5.14 `paceReading` and 04 §2.21's words): a
  goal that builds over time with a plan reads where it stands and its
  pace, as of the day before the card's, so answering doesn't move it.
  The card passes the store's `partsState` (02's `usePartsState`; the web's
  `cardMeta(t, kind, entries, date, { partsState })`), so a plan over a
  private column says nothing until the parts are read, never a figure
  short. Vectors (check-checkin-flow groups `pace: a card’s meta says
  where the goal stands and its pace (cardMeta)` L1011 and `pace: a card
  over a private column waits for its parts (cardMeta, answerReading)`
  L1055; the card's day 17 Dec 2026, `TZ=Europe/London`, en-US; Books: a
  total, 24 books from 1 Jan by 31 Dec, 23 by 10 Dec): `23 of 24 books,
  on pace`; only the first nine logs `19 of 24 books, 3 books behind the
  pace`; with today's answer `23 of 24 books, on pace` still; a card on 5
  Jan 2027 `23 of 24 books, past Dec 31, 2026`; met `25 of 24 books`; the
  plan's first day `23 of 24 books`; a project card, a total in all with
  no date, and a counter's 3,000 push-ups in all: no meta (never `Goal
  3,000 a day`); Sketches, 30 notes from 1 Nov by 31 Dec, `12 of 30
  notes, on pace`, one fewer `11 of 30 notes, 1 note behind the pace`,
  with no goal `Last note yesterday`; Piano, 100 hours in 2026, `84h of
  100h, 11h 53m behind the pace`; a form whose goal sums a private
  column: no meta until the parts are read, then `2,400 of 3,000 reps,
  476 reps behind the pace`.
- **Question** (the screen's `h1`, Gabarito 800, 40/44 phone, 48/52 iPad):
  `questionFor(t, kind, day:)`: the tracker's own `prompt` (D-1), with
  `today` replaced by `yesterday` / `on Thursday` on another day's card;
  else by kind: rating `How was {name} today?`; amount/count `How
  many {unit} today?` or `{Name} today?` (a measured amount's unit is the
  viewer's: `How many km today?`, imperial `How many mi today?`); a workout
  (P8.5) its sport's question, 09's `SPORTS[sport].question` with `today`
  replaced as below (`Did you run today?`, `Did you run yesterday?`, `Did
  you swim on Thursday?`; an unknown sport `Did you work out today?`); time
  `How long for {name} today?`;
  note/choice `Anything for {name} today?`; project `Any progress on
  {name}?`; else `{Name} today?`. Here `{name}` is `lower(name)`: only the
  first letter is lowered, and only when the name starts with an upper-case
  letter followed by a lower-case one (`Mood` → `mood`, `Evening walk` →
  `evening walk`, but `BJJ`, `iPad` and `5k run` stay as typed); `{Name}` is
  as typed (`This tracker` when blank). Another day: `today` becomes
  `yesterday`, `on Thursday` or `on 12 October` (`dayWord`); in the
  tracker's own prompt every whole word `today` is replaced
  case-insensitively, a capitalised `Today` by `Yesterday` / `On Thursday`.
- **Hint** (`hintFor`): rating phone `Tap an answer to log it and move on.` /
  iPad `Pick one to log it and move on.`; yes/no `Tap to log it.` / `Pick one
  to log it.`; choice `Tap one to log it.` / `Pick one to log it.`; on a
  catch-up card append ` It’s logged for {Sunday}.` (or alone `It’s logged
  for {Sunday}.`). Overrides: a card said no to `You said {no run today}.`
  (the whole no lower-cased, `not today` when the kind has none);
  a card logged outside the check-in `Logged earlier today. Change it here if
  you like.` / `Logged on {Sunday}. Change it here if you like.`
- **Context** (phone, rating only): this week's `MiniLine` on the solid
  (`weekSeries`: Mon→today, labels `M T W T F S Today`, today empty dashed).
- **The input** (§4.5).
- **Foot**: `‹ Back` (disabled on the first card), `Add a note` (pencil;
  `Edit the note` when a pending note exists) **only on iPad, or on phone
  when the card has no real no** (D2b/D2c phone show the no instead; the undo
  strip offers the note), the real no (`noLabelFor`), and `Later` (or
  `Next` when reviewing a card you went back to). iPad shows key hints `←`,
  `N`, `L` beside them while asking.

The real no (`noLabelFor`, D-2, D-21; `{name}` is `lower(name)` as above):
amount/time `No {name} today` (`No run today`); a form card: a workout
(P8.5) its sport's noun, `No {noun} today` (`No run today`, `No swim on
Thursday`, `No ride yesterday`; an unknown sport `No workout today`), a form
of lifts (`isLiftForm`) `No training today`, any other form `No {name} today`;
game `No game today`; note/choice/project `Nothing today`; on another day's
card `yesterday` / `on Thursday`. Rating, yes/no and count have none. It is
not offered on a card logged outside the check-in, nor while this card's
clock runs. A no keeps no note.

### 4.5 The inputs by kind (`CardInput.jsx`)

`cardKindFor(t)`: number → `rating` | `yesno` (toggle) | `count` (counter) |
`amount` (value, default); time → `time`; list → `choice` (choice input with
a vocabulary) | `note`; dataset → `workout`; game → `game`; project →
`project`.

| Kind | Input | Answer payload → write |
|---|---|---|
| rating | `RatingInput` with `ratingOptions(t)`: `rating.min`..`rating.max` (each truncated; default 1..5; `max <= min` → `min + 4`), at most 10 options, each labelled with `rating.labels[v - min]`, **else the number itself** (the check-in never falls back to `Awful`…`Great`: those are the presets' words, and the primitive's default is overridden). Tap or digit (1–9, the option's value) logs and moves on. Reviewing shows the logged answer (rounded) selected. | `{ value }` → day entry: `editDay` if the day has one, else `logNumber(op: set)` (the day's total, never a delta) |
| yesno | `YesNoInput`: `Yes` and `No, not today` (132 pt buttons, check and dash). Reviewing shows the pressed one. | `{ value: 1 or 0 }` (D-21: No is a recorded 0 and counts as answered) |
| count | `CountInput` seeded with today's value or 0; `−`/`+` (`One less`, `One more`) by `entry.step`; unit; target suffix `of {8}`; quick picks `countPicks` (presets, the day's target with sub `your goal`, and a step either side when it has no picks of its own); label `{Name}, {unit} today` / `{Name} today`; its own Log | `{ value }` |
| amount | `AmountInput` (drag sideways, arrows, tap to type) starting at `amountStart` (the answer being changed; on an empty day the pick that reaches a weekly sum goal; else the last value before this day; else the first pick; else 0); step one unit at the tracker's precision; min/max from `entry.min/max`; quick picks `amountPicks` (≤3: presets that set, plus the one that reaches the weekly sum goal with sub `reaches {20}`); label `{Name}, in {unit}`; primary `Log {5.9 km}` (white on the card). **Measured** (P8.1, 07's `isMeasured`): the card works in display numbers in the viewer's unit (`km` or `mi`, `figureUnit`) at its dimension's places (`decimals: figureDecimals(t)`, step `figureStep`); min/max are the stored bounds read through `storedToDisplayNumber`; the start is still `amountStart`, which on a measured tracker is the display number of 04's `amountSeed` (`{ display, stored }`, the same candidates in stored integers; 0 when it is nil), the seed keeping the stored integer it came from, and each pick carries its `stored` integer (`5 km`, `5.9 km` sub `reaches 20`, `10 km` → 5000000, 5900000, 10000000; imperial `3.11 mi`, `3.67 mi` sub `reaches 12.43`, `6.21 mi`), so a figure logged as it was offered writes that integer exactly. If the viewer's system changes while the card is up (a resync bringing the account's Units choice), the held figure moves into the new system through its stored integer (07's `typedToStored` with the old system and the seeds it was read in, then `storedToDisplayNumber` and `inputText` in the new one) rather than being read as typed in the new unit | `{ value }` with value > 0, and on a measured amount `{ value, stored }` where `stored` is the seed's or a pick's integer when the typed text (`inputText`) reads the same, else nil; a 0 shows `Set an amount above 0 first, or say no below.` (status line) and writes nothing |
| note | `NoteInput` (5 rows phone, 4 iPad; max 3000), placeholder `A line for {name lowercased}`, button `Log the note` / `Save the note` (changing) | `{ text }` → `addListEntry(t, { text, date })` or `editListEntry` |
| choice | the vocabulary as `Pick`s on the card (group labelled by the question); reviewing marks the chosen one | `{ choice }` → `addListEntry(t, { choice, text: pendingNote, date })` or `editListEntry` |
| workout | `RepeatForm`: title `Same as Thursday?` / `Same as yesterday?` / `Same as 12 October?` / `Same as last time?` / `Same as earlier today?` (`sameAsTitle`), last session's rows (`Squat · 5 × 5 · 80 kg`; a measured column in the viewer's unit, `176.4 lb`), `Log the same again` (white) and `Change it first` (outline). A workout (P8.5): the rows are named by its sport and read as their one-line figure (04's `sessionRows` over 09's `rowFigure`): `Run` `10.2 km · 52:10 · 5:07 /km`, `Run 2` `5 km · 25:00 · 5:00 /km`; a swim `1,500 m · 28:00 · 1:52 /100 m`; imperial `6.34 mi · 52:10 · 8:14 /mi`. Reviewing: `What you logged`, `Keep it` (→ next), `Change it`. No previous session: the form opens directly. | `{ rows: fields[][] }` → one `addRow` per row (note on the first); changing in place `rowChanges` (edit/add/remove). Same again (any form, a workout included) logs the last session's stored `fields` as they are (`prev.rows`' values), so a workout's stored seconds and distance go back unchanged (natively from the stored row, never the heart rate 20's overlay shows on this device, C-231); Change it first opens the form on drafts of those rows, each keeping the row it came from (`seeds`), so a measured cell left as it read writes its stored figure back |
| time | three modes (below) | `{ seconds, category }`, `{ start: true, category }` or `{ stop: true }` |
| project | `Next step: {title}` + `Mark {title} done` (white); no manual step: `No step to tick off here. Its page has every step.` + `Open {Name}`; reviewing `A step is ticked off. Change steps on its page.` + `Keep it` | `{ milestoneId }` → `toggleMilestone` |
| game | `Scores are kept on its page. A game you log there {today | for Sunday} counts here.` + `Open {Name}` (opens the tracker page over the flow); reviewing `Played {today|yesterday|on Thursday}. Scores are on its page.` + `Keep it` | none: a game played that day is linked automatically (§4.7) |

**WorkoutFormView** ("Change it first", inline on the card; port of
`WorkoutForm.jsx`). Props: `tracker`, `fields`, `drafts` (dataset drafts,
04's `rowToDraft(fields, entry, tracker:)`), `seeds` (the entries those
drafts were read from, row for row: a measured cell left as it read writes
its stored figure back, and a workout's moving time drafts as its clock
`52:10`), `onLog`, `onCancel`, `logWord` (`Log` | `Save`), `busy`,
`focusOnMount`, `layout`, and `sport` (09's `sportOf(tracker)`: nil for any
form that isn't a workout, which then draws exactly as before).

- Rows from the previous session (or one blank row); each row a group with
  one control per field: `toggle` → a checkbox; `choice`/`rating` → a menu
  `Picker` with `Not set` first; others → a text field (decimal keypad for
  numbers). Its name (`rowName`): the naming field's value, else on a
  workout the sport's label (`Run`, then `Run 2`, `Run 3`), else `Row {i}`.
  The name is drawn as the row's heading only when there is no naming field
  and it is not a workout's single row (the card's question is its heading
  then); it is always the group's accessibility label. On a workout the
  `Run 2` heading carries the line between runs.
- **Columns**: a workout's in its own order, 09's `orderedColumns(tracker)`
  (Distance and Moving time first); any other form's in the record's.
  Field label `{Label}` or `{Label} ({unit})`, the unit the viewer's for a
  measured column (07's `figureUnit(tracker, field:)`: `Weight (lb)`,
  `Distance (km)`); a workout's moving time (`isMovingField`) is labelled
  `Moving time` with no unit. Required ones say so to VoiceOver
  (`required`).
- **Moving time** (P8.5): one text field, placeholder `h:mm:ss`, no
  autocorrection, taking `h:mm:ss`, `mm:ss` or a bare number of minutes
  (`52` is 52 minutes; `5:75` doesn't read; 04's `dataset.js` reads and
  writes it, so a row stores whole seconds). Marked invalid
  (`.accessibilityValue` with the error) on the row whose time didn't read
  until any field in the form changes: every edit clears both the mark and
  the error line (the web's `setValue`).
- **A locked column** (P8.3, 08's `usePrivateInputLocks(tracker, edited)`;
  `edited` is nil for new answers, and when answering again (`Save`) the
  first seed without its part, else the first seed): a private column whose
  value can't be written here is locked on every row: a read-only, empty
  text field that stays focusable (read as dimmed, the web's
  `aria-disabled`), with its reason as a full-width line under it, which is
  also its accessibility hint (08's `fieldPrivacy.js#PRIVATE_LOCK_WORDS`:
  `Kept in your private space, which isn’t available here.` where the part
  can't be written, `Kept in your private space, which hasn’t loaded yet.`
  when changing stored rows before this session has read the parts). A locked
  column is never written and never required (08's `rowLocks.js`:
  `unlockedDefs`, `heldDraft`). When the locks change while the form is up,
  a column that locks empties on every row and one that unlocks takes its
  row's value back from its seed, as the store holds it now (the entry in
  `seeds` with the seed's rkey, joined with its part once read, else the
  seed it was read from), and the row's seed moves to that entry.
- **Units while it is up** (P8.1): if the viewer's system changes, every
  measured cell moves into the new system through its stored integer (its
  seed's when the cell still reads as it did), never re-read as typed.
- `Remove {row name}` (×) per row when there is more than one; focus moves to
  the next row, else the add button.
- The add button (outline, plus): `Add another {noun}` on a workout (`Add
  another run`), else `Add a row`; adds a blank row and focuses its first
  field.
- Validation on submit, in order: on a workout, the first row whose moving
  time doesn't read → 04's `MOVING_ERROR` `Moving time needs h:mm:ss, mm:ss
  or minutes.`, prefixed `{row name}: ` when there is more than one row
  (`Run 2: Moving time needs …`), focus to that field; then the first filled
  row missing a required field → `{Squat} needs {weight and reps}.` (alert,
  focus to the field), or, for a figure that is there and can't be read or is
  too large to keep, `{Bench}: {Sets} needs a number, like 12 or 7.5.` (04's
  `unheldWords`); then nothing filled → `Fill in at least one row.`
  Each row's fields are written through 04's `draftToFields(openDefs, draft,
  tracker:, seed:)`.
- Foot: `Cancel` (back to the repeat view; only when there was one) and the
  primary, busy while writing: a workout `Log the run` (none or one filled
  row), `Log 2 runs`, `Save the run`, `Save 2 runs` (09's `countWords`); any
  other form `Log` / `Log 1 row` / `Log {n} rows` (or `Save …`). Vectors:
  `t4.mjs` at `ddecb23`.
- The form's accessibility label: `Change the {plural}` on a workout
  (`Change the runs`), else `Change the rows`.
- Layout: on phone a workout's fields sit two to a line; on iPad a workout's
  fields flow in columns at least 132 pt wide
  (`LazyVGrid(columns: [GridItem(.adaptive(minimum: 132))])`), any other
  form's row is one line. A locked field's reason takes the whole line.
- On phone the form takes focus (not a field, so the keyboard doesn't cover
  the rows); on iPad the first field.

**Time card** (`TimeCard`):

- This tracker's clock running and started on the card's day: `ClockFace`
  running (elapsed ticking, line `Since {19:40}`, categories locked) with
  `Stop` → `{ stop: true }` (no Undo for a stop).
- Logged (reviewing): `RepeatForm` `What you logged` with one row per session
  (`{category or "Session"}` · `1h 06m`), `Keep it`, `Change it` (→ amount mode).
- Amount mode (always on a catch-up card; "Log a time instead"): category
  `PickGroup` (`Category`, ≤3 columns), `AmountInput` in minutes (starts at
  30, or the logged total rounded to minutes when changing; step 5,
  0–1440, unit `minutes`, picks `15m`, `30m`, `1h` (`formatDurationPadded`,
  verified), label `{Name}, in
  minutes`), primary `Log {30m}` / `Save {30m}` (`Log` / `Save` at 0; 0 writes
  nothing); the starting category is the running clock's, else the logged
  session's, else the first category; a
  way back `Use the clock instead` (or `Cancel` when changing a logged
  answer); on iPad the way back and Log share a row.
- Clock mode (default today): `ClockFace` stopped with the categories, line
  `Starting it stops {Other} at {42m}.` (another clock runs) / `{1h 06m}
  today` / `Nothing yet today` (or the catch-up day's word), Start label
  `Start the clock`; under it `Log a time instead` (outline).
- A start stops whatever clock runs (its undo restores that clock); a start
  on another day's card is refused.

Switching modes moves VoiceOver/keyboard focus to the first control of the
new view, and back to the switch when it closes.

### 4.6 Around the card

- **Undo** (strip): reverts the last action (§4.7) and shows that card
  again (enter `back`). A count reopened from an earlier visit has no Undo
  (its undo would assume an empty day).
- **Add a note** (strip, for the previous answer when it was an answer, not
  a no or a Later, of a kind that keeps a note: rating, amount, count,
  yes/no, workout, time or choice; never note, project or game) and **Add a
  note** on the card (the current card, when `takesNote(kind)`: not note,
  project or game; and not on a card said no to): opens `NoteSheet`.
  Strip words by action: an answer → `answerReading(…).strip` (`Good`,
  `done`, `not today`, `5.9 km`, `8 of 8`, `same as Thursday`, `2 rows`,
  `noted`, the choice, `1h 06m`, `clock started`, `clock stopped`, `a step
  done`, `played`; a measured amount in the viewer's units, `5.90 km`; a
  workout's one row its figure `10.2 km · 52:10 · 5:07 /km` (the sport's
  label when the row has none), more than one counted `2 runs`); a no → the no lower-firsted (`no run today`, or `not
  today`); Later → `saved for later`.
- **Later**: puts the card at the end of this visit's queue and in this
  device's Later list for the occurrence (never stored on the PDS).
- **Back** / **Next**: move between cards; an answered card reopened shows
  its answer, which stays until changed.
- **Desktop queue** (`CheckinQueue`, a `nav` titled `Tonight` / `This
  morning` / `This afternoon` (by hour) / `Last night` / `Then` (another
  day)): rows done (check, name, reading at the right, e.g. `8 of 8`, `Done`,
  `Good`, `5.9 km`, `Same as Thursday`, `Later`, `No run today`), current
  (`Now`, `.isSelected`), to come (label dot). A done row is a button `{Name},
  {reading}. Change it` → `show(uri)`.
- **Context column** (`CheckinPanel`s, iPad): rating → `{Name}, this week`
  with the dark `MiniLine` and the note `Average 3.3. Yesterday: Good.`
  (`Saturday: Good.` on a catch-up); amount/count/time with any value this
  week → `{Name}, this week` with `MiniBars` (time in minutes, `{v}m`;
  a measured amount in the viewer's units through 07's `measuredFigure`;
  other amounts `{v} {unit}`); yes/no with past days → text `Done {k} of {n}
  day(s) so far.`; any kind but workout with an earlier note → `Your note
  yesterday` / `Your note on Thursday` / `Your last note` with the note's
  text.
- **Keys line** (iPad, shortcuts on): `Keys: 1 to 5 answers, ← goes back, N
  adds a note, L saves it for later, Esc leaves. You can turn keys off in
  Settings.` built by `keysLine` (only the keys that do something here; `L
  goes to the next` when reviewing; the rating part is `1 to {min(count,
  9)} answers` and appears only on a rating card; verified with node).

**NoteSheet** (`ResponsiveSheet`, `.medium` detent):

- Title `A note on {Name}` (`this answer` without a name); description when
  the card isn't answered yet `It’s saved with your answer.` / `It’s saved
  with your answer. Saying no drops it.` (the card has a real no).
- `NoteInput` (label `Note`, hidden; placeholder `How did it go?`; 4 rows;
  max 3000; focused on open, keyboard up), button `Keep the note` (pending) /
  `Save the note`; an empty note may be saved only to clear an existing one.
- Privacy line: `The note is public, like the answer.` (globe) / `The note is
  off your profile, like the answer.` (eye-slash).
- The button colour is the tracker's label solid.
- Save: pending → kept in the session and written with the answer; answered
  → written to the answer's entry (`editDay(…, note:)`, `editListEntry(text:)`,
  `editRow(note:)`, `editTimeEntry(note:)`, or `setClockNote` while its clock
  runs).

### 4.7 The flow engine (TrackerKit `CheckinFlowEngine`, port of `useCheckinFlow`)

State: `phase` (`loading | unloaded | unread | missing | empty | none |
ready | lost`, plus the `summary` hand-off), `none {next, paused, logged}`,
`rkey` (the occurrence),
`view` (a card you went back to), `enter` (`forward`/`back`), `last` (the
undo plan), `sessionLater` (this visit's Later URIs), `notes` (pending notes
by URI), `busy`.

Opening (once per cover; again on `retry`):

1. Wait until the store is ready and settled (a load came back this session,
   or offline, or 8 s passed). While waiting, `store.status == .error` →
   `unloaded`.
2. No such check-in → `missing` when the check-ins record is known
   (`store.checkinsKnown`: read, or confirmed absent), else `unread` (only a
   record that was read can say it isn't there). Nothing it could ask today
   and no `start.rkey` → `empty`.
3. `start.rkey` names an existing occurrence → resume it.
4. Else `resolveOccurrence(checkin, now, ctx)` (with last night's let-go
   occurrences read as finished): `resume(rkey)`; `start(date, n)` →
   `startOccurrence(id, date, n)` (nil → `none`); `summary(rkey)` → show the
   summary; `none(next, logged)`.

Derived: `sequence = sequenceFor(checkin, occ, trackers, entries, later,
date)` (done items first in check-in order, then the queue; statuses
`answered | skipped | logged | ask`), `head` (first `ask` not put off this
visit), `current = view ?? head`, `index`, `nextAsk`, `progress {total,
current, states}`.

Answer (`answer(item, payload)`), one at a time (`busy`), each through the
store's own action for the kind (data-map §2.2; spec §5 "the day's total,
never a delta"):

- number kinds: `editDay(t, date, scaled, note?)` when the day has an entry,
  else `logNumber(t, scaled, op: .set, date:, note:)`. `scaled` is the
  payload's `stored` when it carries an integer (a measured amount's figure
  offered as it was: the start or a pick); else, on a measured amount, 07's
  `typedToStored(t, value, seeds: [the day's stored value, when it has
  one])` (so the day's own value saved as it read keeps its integer); else
  `toStored(value, scale)` as before.
- note/choice: `addListEntry` / `editListEntry`; workout: `addRow` ×n /
  `rowChanges` edit-add-remove. The rows are whole (the form's, or the last
  session's joined with their parts); `addRow` and `editRow` split them by
  each column's visibility (02, 08). New rows go through 08's
  `rowLocks.js#lockedOnce(rows, privateInputLocks(t, writable:
  privatePartSpace() != nil))`: where a private column can't be written
  here, the first row holding a locked value goes whole (so the store says
  once that it kept it out) and later rows drop it; time: `addTimeEntry` with
  `sessionTimesFor(date, secs, now, startedAt)` (ends now today; on another
  day ends at the occurrence's start that day, else 21:00) / `editTimeEntry`
  (+ delete extra sessions) / `startClock` / `stopClock`; project:
  `toggleMilestone`.
- Then the occurrence: `answerOccurrence(rkey, uri, entryRkey:)` for each
  appended entry (D-19), or once when it wasn't answered.
- Record the undo plan `{ uri, before {answered, skipped, entries}, added,
  edited, removed, number, clock, stopped, milestone }`; drop the pending
  note; move on (or, when the card was reopened from the summary, go back to
  the summary carrying the plan).

Skip (the real no): delete this occurrence's entries for the card, then
`skipOccurrence(rkey, uri)`; undoable. Not on a `logged` card.

Later: `CheckinDevice.setLater(id, date, uri, true)` + `sessionLater`;
undoable.

Undo (`revert`): `unanswerOccurrence(rkey, uri, reopen:)`; number → clear
this app's record of the day (`own: true`, web D-59: never another app's) and
`restoreEntry` every one the day had before; appended → delete added, restore
edited/removed; a started clock → `cancelClock`, restore the clock it
stopped (`restoreClock`) and delete that session; a milestone → toggle back;
skip → restore removed entries; then put the occurrence's answered/skipped
state back as it was. Shows that card again.

Linking (D-19): while ready and not busy, a time card answered with the
clock gets its session linked when it appears (stopped anywhere), and a game
card still asking is answered by a game played that day on its page that no
other occurrence of this check-in claimed. **An imported workout** (P8.6):
a workout card (`isWorkout`) still asking is answered by the workouts
imported from a file that day, 04's `importedRowsOn(entries, date,
exclude:)`: rows with `auto == true`, never a `backfill` (an archive), on
the card's date, oldest first by `startedAt`, leaving out every rkey this
check-in already claimed or lists and every rkey any other occurrence that
day lists (`readOccurrence(r).entries` of each record whose rkey isn't this
one: one import answers one check-in, so a second check-in asking the same
tracker keeps asking). Each found row is linked with
`answerOccurrence(rkey, uri, entryRkey:)`, once per `{uri}|{rkey}` for the
cover's life. A workout logged by hand on its page is left to the card, as
before. So the summary draws the import's route (§5) and the card never
invites the run twice. Natively `importedRowsOn` reads the store's stored
rows, never 20's `HealthOverlay`, and a workout tracker's Health link does
not make it `logsItself`, so its card still asks (C-214).

Seeding the strip on resume: the newest answer written after the
occurrence started (by entry `createdAt`) becomes `last` (not for an
already-finished occurrence, a card reopened from the summary, or when an
undo was carried in). A non-number answer whose entries include an `auto`
row is never the one seeded (it was linked, not written here: its Undo
would delete the import).

Finishing: when nothing is left but cards put off this visit, and the
occurrence has at least one done item (and, for an anytime or count
check-in started in this visit, something was actually answered or skipped),
`finishOccurrence(rkey)`, then show the summary with the last undo plan
carried (`{ ...plan, text, name, reopen }`). Preload nothing (Swift).

Lost: the occurrence existed and vanished after a load while the store is
ready → phase `lost`.

`retry()` returns when it is done (the screen's Try again is busy until
then): in `unloaded` or `unread` it is `store.refresh()` (errors swallowed;
the card stays meanwhile; a load that lands opens the occurrence through
step 1 again, one that fails leaves the card); in any other phase it
re-opens from step 1 (clearing `view`, `last` and the started/finishing
latches).

### 4.8 Check-in accessibility

- The question is the screen's `h1`; when the card changes (not on the
  first card) move VoiceOver focus to it (`@AccessibilityFocusState`), after
  the transition. It is described by its position, hidden text
  `Question {3} of {6}` (`CheckinCard`'s `position`, read as the question's
  `.accessibilityHint`), so landing on the next question says where you are
  (spec §8).
- The iPad context column is a container labelled `About {Name}` (the
  tracker's name; it was `Context`).
- The progress: `.accessibilityElement()` with label `Check-in progress`
  and value `Question 3 of 6`; `.accessibilityAdjustableAction` not used.
- The undo strip's words are announced when they change
  (`AccessibilityNotification.Announcement("{Mood: Good}")`); its buttons are
  not re-read.
- RatingInput: one element per answer named `4, Good` with `.isButton`, the
  logged one `.isSelected`; or a single adjustable element whose value is
  the focused answer and whose activate logs it (VoiceOver users then swipe
  up/down to choose and double-tap to log).
- AmountInput: an adjustable element (`.accessibilityAdjustableAction`) with
  value `5.9 km`; double-tap opens the text field.
- WorkoutFormView: each row a container labelled with its name (`Run 2`);
  a locked field is focusable, read as dimmed with its reason as its hint;
  a moving time that didn't read carries the error as its value until it
  changes, and the error line is announced when it appears.
- Every foot button ≥ 44 pt; Back says `Back` (disabled reads dimmed).
- Custom actions on the card (rotor): `Back`, `Add a note`, `Later`, and the
  no, so VoiceOver users needn't swipe to the foot.

---

## 5. The summary (`CheckinDone.jsx`, D3)

`FlowRoute.checkinDone(id, rkey, last)`; no top bar (the end of the flow).
Esc / Done → Home (dismiss the cover). Releasing celebrations here says what
the check-in completed (goal, level). Held composer previews open here. The
screen names itself `{Evening check-in} summary` (§2.3), and its h1 starts
with the check-in's name as hidden text (`{Evening check-in}: ` before
`That’s today.`), since `That’s today.` doesn't say which check-in. The
route's hint (00 §3.14 `RouteHints`) carries, beside the occurrence and the
carried undo, the card the summary reopened (`card`, its tracker URI), set
when that card comes back (its answer, or Esc); when it matches the
occurrence on screen, that card's row takes VoiceOver focus once drawn (a
row that is gone leaves focus on the screen), since the card and the summary
swap with replace navigations that the Back rule (§2.17) doesn't see.

Occurrence: `rkey` from the route, else `summaryOccurrence(id, records,
today)` (today's newest started, else yesterday's).

States, in order:

- **Didn't load** (live, keyed by `LoadRetry.attempt`, §2.16; registered with
  `LoadErrorCenter`): the first load failed (`store.status == .error`) →
  `Your trackers didn’t load` / `Check the connection and try again.`
  (offline `They load when you’re back online.`); or the check-ins record
  is unknown (`ready`, no such check-in, `!checkinsKnown`) once a load came
  back (`settledAt`) or offline → `Your check-ins haven’t loaded yet` /
  `This device couldn’t read them just now.` (offline `You’re offline, so
  this device can’t read them yet.`). Online `Try again` (primary, busy
  `Loading`) and `Home` (secondary; offline `Home` alone, primary). On the
  summary's light column, the h1 the hidden check-in name.
- Store not ready, or the record unknown while a load is still out →
  skeletons (150×14, 240×38, three rows), label `Opening the summary`.
- No check-in (the record read) → `This check-in isn’t here` / `It may have
  been deleted.` / `See your check-ins`.
- No occurrence → `Nothing checked in yet today` / `When you answer it,
  every answer shows here.` / `Start {evening check-in}` (opens the flow).

Layout (phone, D3; on iPad the same column, **max 560 pt**, centred on the
`--page` background (the summary has no canvas or surface panel), 40 pt more
top padding, the foot at the column's bottom):

1. Sync pill (if any).
2. Date line `Sunday 18 October` (`longDate`), title `That’s today.` /
   `That’s {Sunday}.` (h1), line `summaryLine`: `Five answered, one for
   later. Tap any to change it.` (parts: `{n} answered` (items `answered` or
   `logged`), `{n} said no to` (`skipped`), `{n} for later` (`ask` items on
   this device's Later list), `{n} still to ask` (the other `ask` items);
   zero parts left out; numbers 0–10 in words, digits above (`12 answered,
   one said no to.`); the first letter capitalised; iPad `Choose
   any to change it.`; nothing: `Nothing answered yet.`). The rows use
   `sequenceFor(…, order: .checkin)` (every item in the check-in's own
   order).
3. `List` labelled `Your answers`: every tracker in the check-in's order;
   row = 32 pt RowIcon + glyph, name, the value at the right, a chevron; tap
   → reopen that card in the flow (`start: { rkey, card: uri, from:
   .summary }`). Values (`answerReading`): bold `8 of 8` + dim ` · goal
   reached`; `Done`; `Good`; `5.9 km` + ` · 20.0 of 20 this week`; `Same as
   Thursday`; `2 rows` (one row: its name); the note's title, else its text,
   whitespace collapsed, cut past 28 characters to the first 27 (trailing
   space trimmed) + `…` (JS length, i.e. UTF-16 units: count
   `utf16` in Swift for parity); the choice; `1h 06m ·
   Fiction`; `Clock running`; `Clock stopped`; `A step done`; `Played`; a
   skipped card dim `No run today`; later dim (clock icon) `Later, open till
   noon` (times) / `Later, open this week` (weekly count) / `Later, open
   today`; not asked dim `Not asked yet`. An off-profile answer (not skipped)
   is preceded by the eye-slash and the hidden words `Off your profile, `.
   A measured amount reads in the viewer's units (`5.90 km` + ` · 20.00 of
   20 this week`, check-checkin-flow at `ddecb23`). A workout (P8.5): one
   row its figure (`10.2 km · 52:10 · 5:07 /km`, a ride `24.3 km · 1:00:00 ·
   24.3 km/h`), more counted (`2 runs`). **A workout's route** (P8.6): an
   answered (not asking) workout whose rows for this occurrence include one
   with a route draws the newest such route small as a thumbnail under the
   reading, at the row's trailing end (a column aligned to the end, 4 pt
   apart, so the value is never wider than its reading and the name keeps
   its room); the row grows to hold it, while the tile, the name, the
   reading's first line and the chevron stay centred on the row's first
   52 pt line, as every other answer's are: 12's `RouteFigure` (over 10's
   `RouteLine`) with the
   polyline of 08's `fieldPrivacy.js#routeOf(entry)` (the owner's own, so a
   route kept in the private space shows here too), in the tracker's
   colour, size small, tone surface, named by 09's `routeLabel(tracker,
   day: dayWord(date, today))`: `Route of the run today`, `Route of the run
   yesterday`, `Route of the run on Thursday`, `Route of the swim today`
   (`t4.mjs` at `ddecb23`). The reading keeps the distance; the figure's
   name leaves it out. A workout imported from a file answers the card
   (§4.7), so this is where an import's route first shows.
   **The pace** (P9.2, D-30; 04 §2.2.7, over 05 §2.5.14 `paceClause` and
   04 §2.21's words): the rows pass `pace: true`, the summary's `now` (the
   minute clock) and the store's `partsState` to `answerReading`, so an
   answer to a goal that builds over time with a plan says its pace in the
   dim extra after the value, counted over every entry, today's answer
   with it: `{value}` + ` · {pace}`. The value never carries it, and the
   Bluesky post's lines (read without `pace`) never say it. The pace only
   fills an empty extra: a reading that has its own (the week's `{n} of
   {goal} this week`, `goal reached`) keeps it. A skip, a
   project, a goal with no plan, one met by this answer, and a plan over a
   private column whose parts aren't read say nothing. Vectors
   (check-checkin-flow group `pace: the summary’s rows say it after an
   answer (answerReading, pace: true)` L1079, and L1055 for the parts;
   17 Dec 2026, `TZ=Europe/London`, en-US; Books as §4.4's, one book
   answered today after only the first nine logs): `1 books` + ` · 2
   books behind the pace` (the value `1 books` is the tracker's free-text
   unit as typed); the same at 21:00; met by this answer (24 of 24):
   nothing; an answer on 5 Jan 2027 ` · 1 books to go, past Dec 31,
   2026`;
   the fixture's Run (no plan; its reading `Done`, no extra) the same with
   `pace: true` as without; the form
   over a private column: nothing until the parts are read, then ` · 426
   reps behind the pace` (today's row counted).
4. **Streak card** (`--fill`, **24 pt radius** `--r-card`, 16×20 padding,
   value 28 pt): `Check-in streak`, the value
   (`24 days`, `1 day`, `6 weeks`, `1 week`), the rule (`Days you checked in.
   One rest day a week is fine.` (times, random, count of 1 a day) · `Days
   you checked in {twice | n times}. One rest day a week is fine.` (a daily
   count above 1) · `Weeks you checked in {once | twice | n times}.` (a
   weekly count) · `Days you checked in.` (anytime)); hidden when the streak
   is under 1; accessibility label `Check-in streak, 24 days`.
   **What it earned** (web P21.4, D-46), 10 pt under it: one line on `--fill` with the
   same radius, 12×20 padding, `36 XP` (body, heavy) and at the other end `140 to
   level 8` (caption, `dim`), under each other where they don't fit; label `This
   check-in earned 36 XP`, value `140 to level 8`. The words are
   `LevelingModel.earned(by: summary, locale:)` (04 §2.14.5b, 05's `earnedWords`);
   nothing is drawn when it earned nothing.
5. **Race row** (card row → the challenge) when an answered tracker counts
   in an active challenge: title `Now 2nd in Autumn kilometres` (only when
   the board has someone else on it; else just the name, `A challenge` when
   unnamed; ordinals `1st 2nd 3rd 4th … 11th 12th 13th … 21st`), subtitle
   `53.5 km in October` (start and end in the same calendar month, month in
   the user's locale) / `… so far`; a measured challenge in the viewer's
   units through 06's `challengeView.js#readingFormat` (`14.10 of 20 km`).
   A tracker that stopped counting (P8.3: what it counts went private)
   has no figure: the subtitle is 06's `challengeStoppedWords(status,
   trackerName)` (`Heart rate is private now, so Ride doesn’t count
   here.`, the words §3.8 gives). The challenge is
   `useJoinedChallenge(now, trackers: answeredURIs)` (§3.8): of the
   challenges the answered trackers are bound to, the active one ending
   soonest (`pickChallenge`), read as a challenge's page reads it, so an
   ended or upcoming challenge on the same tracker can't hide the active one
   (the p618 fix, shipped); shown only while it is active, by its days:
   `Groups.phaseOf(challenge, now:, cal:) == .active` (#177; the web's
   `phaseOf(challenge.value, now) === 'active'`), so the row still shows
   on a challenge's last evening (§3.8's vectors).
6. The one privacy sentence (`privacySentence` over the answered trackers):
   `Your answers are public.` / `{Name} is public.` / `Your answers are off
   your profile.` / `{Name} is off your profile.` / `Mood is off your
   profile. The rest is public.` / `{Four} of these are off your profile.
   The rest is public.` A form whose columns have a visibility of their own
   (P8.3) names them as `{tracker}’s {column}`, an off-your-profile column of
   a public tracker joining the off-your-profile names, a private one said
   to be kept in your private space, then `SpaceCopy.notEncrypted` once,
   last (04's `checkinFlow.js#privacySentence`; check-checkin-flow at
   `ddecb23`): `Ride’s Calories is off your profile, and Ride’s Heart rate
   is kept in your private space. The rest is public. {notEncrypted}` ·
   `Mood and Ride’s Calories are off your profile, and Ride’s Heart rate is
   kept in your private space. The rest is public. {notEncrypted}` · `Ride’s
   Heart rate is kept in your private space. The rest is public.
   {notEncrypted}` · every tracker off your profile: `Your answers are off
   your profile, and Ride’s Heart rate is kept in your private space.
   {notEncrypted}` · an unlisted form: `Ride is off your profile, and Ride’s
   Heart rate is kept in your private space. {notEncrypted}` · four or more
   kept: `Four columns are kept in your private space. The rest is public.
   {notEncrypted}` · off your profile alone, no sentence after it: `Ride’s
   Calories is off your profile. The rest is public.` · every column public
   reads as before. The sentence is a space surface, so the not-encrypted
   words are never left out when a column is kept in the private space.
7. Foot (bottom bar, rule on top, placed with `.scrollFoot` on the
   summary's scroll view, 10 §6.5; #176's `<ScrollFoot>`, so the answers
   fade into it while they run on under it): the carried undo strip (`{Run}: {5.9 km}`
   + `Undo` → reopen the flow on that card and revert it there; shown only
   when the carried plan's occurrence is the one on screen and its tracker is
   in this check-in); then a
   secondary — `Carry on` while questions are still to ask (resume the flow),
   else `Share to Bluesky` when something was answered (composer with
   `checkinSummaryPayload`: only public, non-space answers, their figures in
   American English whatever the reader's signs, 00 C-274; the streak only
   when `preferences.showStreak`) — and the primary `Done`. A dataset
   answer's line is 06's `shareText.js#datasetShareLine(tracker, rows)`
   (P8.3, P8.5): the rows' names, read from each row's public value of the
   naming column, each name once (`Squat, Bench press`; an empty cell, or no
   naming column at all, reads `Row {i}`, counting from 1); the count (`3
   rows`, `1 row`) only when the naming column is off your profile or
   private, or the tracker is in a space; a workout how far, from public
   columns only, in the composer's units: `Ran 10.2 km in 52:10`, `Ran
   15.2 km across 2 runs` (the distances summed; a row saying no distance
   still counts in `2 runs`), `Swam 1,500 m in 28:00`, `Rode 24.3 km in
   1:00:00`, imperial `Ran 6.34 mi in 52:10`, moving time not public `Ran
   10.2 km`, distance not public, in a space, no distance column or no row
   saying how far `2 runs` (`1 run`); a sport the app doesn't know reads its
   row's figure, or `15.2 km across 2 workouts` (check-sharing at
   `ddecb23`). The post's card carries a route
   only when exactly one of a dataset answer's rows has a **public** route
   (08's `broadcastRoute`: the stored public entry's, never a part's), as
   the payload's `route`, drawn coarse on the OG card in the tracker's
   colour (06's `og.js`).

---

## 6. Check-ins list (`Checkins.jsx`; `/check-ins`)

Pushed on the You tab (from You's `Check-ins · 3` row, a tracker page's
"Asked in", Settings). Sub-page: back button to the opener, title
`Check-ins`. The web shipped the p618 fix with `hooks/useYouBack.js`
(`useYouBack('you')`): opened from You or Settings and pushed, the back
link names that page and pops to it; otherwise (a toast, a shared link)
`‹ You`. The system back title already names whichever pushed it. Since
2027-01-01 the web's link also names Home when Home's `Check-ins are paused`
row opened the page, which then stays in Home; pushed from any other page it
reads `Back` and pops there, and only a cold open reads `‹ You` (web spec
§10.51). Not carried (00, I-145): from Home the app shows the list on the
You tab.

States:

- Unknown and settled (read failed or offline before it ever loaded):
  `Empty` (alert, live, keyed by `LoadRetry.attempt`; registered with
  `LoadErrorCenter`, §2.16) `Your check-ins haven’t loaded yet` / `You’re
  offline, so this device can’t read them yet.` or `This device couldn’t
  read them just now.` + `Try again` (online only; secondary, small, busy
  `Loading` while pressed and while `store.retrying`) → `store.refresh()`.
  While it runs again the card stays (it used to fall back to the loading
  rows).
- Loading: two skeleton rows, `Loading your check-ins`.
- None: `Empty` (calendar icon) `No check-ins yet` / `A check-in asks about a
  few trackers, one card at a time. Without one, you log everything from
  Trackers.` + `New check-in` (primary, plus), then the privacy line.
- Some: an `insetGrouped`-style card list (hidden heading `Your check-ins`):
  rows title (`Evening`), subtitle `checkinRow` (`Every day at 20:30 · 6
  trackers`, `Weekdays at 07:00 and 12:30 · 2 trackers`, `Every day · no time
  on this device yet · 3 trackers`, `3 times between 10:00 and 20:00 on
  weekdays · 1 tracker`, `Twice a week · 4 trackers`, `When you start it · 2
  trackers`), prefixed `Paused · ` when paused; → setup. Then the privacy line
  (`PrivacyNote` globe): `Anyone can see when you check in and what you skip.
  The times you set aren’t public.`
- At 32: `You have 32 check-ins, the most there can be. Delete one to make
  another.`
- Actions: `New check-in` (hidden while ordering and at 32) and, with more
  than one, `Change the order` / `Done`. Ordering: native `List` with
  `.onMove` in `EditMode.active`, **plus** explicit `Move {Name} up` / `Move
  {Name} down` buttons (VoiceOver, keyboard): each move writes at once
  (`reorderCheckins(ids)`, offline-first), keeps focus on the moved row's
  button and announces `{Evening} moved up, 1 of 3.` If a sync leaves one
  check-in (deleted on another device), the list leaves ordering and `New
  check-in` comes back (the p618 fix, shipped: ordering is `wanted &&
  rows.count > 1`). On phone the two actions stack full width in one column
  (spec §6).
- **Pause check-ins** section: when paused, `All of them are paused until
  {Monday 26 October}.` + `Resume now` (busy `Resuming`) →
  `resumeCheckins()`, toast `Check-ins are back on.`; else a `DatePicker`
  (`Until`, minimum tomorrow, default a week ahead) with hint `They come back
  that day. Paused days don’t count against a streak.` and `Pause all` (busy
  `Pausing`) → `pauseCheckins(localMidnight(day))`, toast `Check-ins are
  paused until {Monday 26 October}.`; error `Pick a day after today.`
  (`untilWords` adds the year when not this year, and `, 14:00` when not
  midnight).

---

## 7. One check-in's setup (`CheckinSetup.jsx`, `useCheckinSetup.js`, `Reminders.jsx`; `/check-ins/:id`)

Pushed on the You tab; `new` creates. Title `New check-in` / `{Name} check-in`
/ `Check-in`; back to `Check-ins`.

States: loading (`Loading the check-in`, six skeleton lines); unloaded
(same copy and the same `LoadRetry` Try again as §6; `useCheckinSetup` no
longer has a `retry`/`retrying` of its own, and while a load runs again the
card stays); missing `This check-in isn’t here` / `It may have been
deleted, on this device or another.` + `Your check-ins`; full (new at 32)
`You have 32 check-ins` / `That’s the most there can be. Delete one to make
another.` + `Your check-ins`.

`CheckinSetupModel` (app) wraps TrackerKit `CheckinSetupDraft` (port of
`utils/checkinSetup.js`): one draft of everything, written on one Save. While
nothing is unsaved the draft follows the stored check-in; Discard returns to
the stored one.

### 7.1 Form (a `Form`/scroll of sections; iPad 680 pt column)

1. **Name** (`TextField`, label `Name`, max 64, placeholder `suggestName`:
   `Evening` / `Morning` / `Midday` / `Night` / `Weekend review`; error
   `Give it a name, like Evening.` / `Give it a name.`).
2. **Trackers** section:
   - Checkbox list `Ask about`: every tracker sorted by name, the ones that
     can't be added last; description per row: why it can't be asked (`In a
     space, so it can’t be added: anyone can look up a check-in`; `Logs
     itself from {source}, so a check-in doesn’t ask it`; `Archived, so it
     isn’t asked`) or `Also in the Morning check-in` / `Also in the Morning
     and Midday check-ins`. Space trackers disabled; a connected one can only
     be taken out. Error `Pick at least one tracker to ask about.` or `A
     check-in can ask up to 64 trackers{, counting 2 deleted ones it still
     lists}. Take {n} out.` No trackers: `You have no trackers yet. Make one
     from Trackers, then add it here.`
   - `In this order` (h3) + note `A tracker asks the same question in every
     check-in it is in.`; an ordered list (`Ask order`): position number,
     RowIcon, name (+ why when not asked), Move up/down buttons (`Move {Run}
     up`), announce `{Run} moved up, 2 of 6.`; native `.onMove` too. Under
     each asked tracker a **Question** field (`Question` + hidden `for
     {Name}`, placeholder = the default question, max 120 graphemes
     `PROMPT_MAX`).
   - **Native addition (Foundation Models):** a small `Suggest` button beside
     each Question field when `SystemLanguageModel.default.availability ==
     .available`, generating one short plain question in the app's voice
     (sentence case, no exclamation marks) from the tracker's name, unit and
     kind via a `@Generable struct CheckinQuestion { var text: String }`
     (app target; `FoundationModels` is Apple-only);
     the result only fills the field (the user saves). Hidden when the model
     is unavailable.
3. **When it asks** section: four `ChoiceCard`s (radio): `At set times` /
   `On the days you pick`; `At random moments` / `A few times a day inside a
   window, for sampling something like mood`; `A number of times` / `Per day
   or per week, whenever you like`; `When you start it` / `No schedule`. The
   chosen card expands its fields:
   - times: `Times on this device`: one `DatePicker(.hourAndMinute)` per
     slot (`Time 1`…; remove `Remove {20:30}` / `Remove time {n}`), `Add a
     time` (max 24), hint `timesNote` (only for a stored `times` check-in:
     more filled times than its count → `It asks {once | twice | n times} a
     day, so this device uses the earliest {one | n}.`; fewer → `A time left
     empty isn’t set on this device, so that one shows up when you open the
     app.`; equal → nothing; hidden while the times show an error), errors `Add a time, like
     20:30.` / `Two of the times are the same. Change one or take it out.`;
     then **Days**: seven toggle chips `Mon`…`Sun` (accessibility the long
     names), error `Pick at least one day.`
   - random: `Times a day` stepper 1–24 (`One time fewer a day` / `One more
     time a day`), `Between` and `And` time pickers, hint `This window runs
     past midnight.`, errors `Give the window a start and an end.` / `The
     window needs to end at a different time.`; Days.
   - count: `How many times` stepper (`One time fewer a {day|week}`), `Per`
     segmented `Day` | `Week`.
   - Then the privacy line (`PRIVACY_LINE`).
4. **Reminders** (§7.4).
5. **Pause or delete** (existing only): checkbox `Pause this check-in` /
   `It won’t ask, and paused days don’t count against its streak.`; `Delete
   this check-in` (secondary) → confirmation (`.confirmationDialog` on
   phone, alert-style sheet): title `Delete the {Name} check-in?`,
   message `Its past check-ins stay in your history, and your trackers keep
   everything they logged. This device forgets its times.`, buttons `Keep
   it` / `Delete` (destructive role, but not red text in our tokens: use
   ink). Delete leaves the page first, forgets the reminder, calls
   `deleteCheckin(id)` and toasts `Deleted the {Name} check-in.`
6. **Save bar** (placed with `.scrollFoot` on the form's scroll view, 10
   §6.5, so the form fades into it while it runs on under it; #176's
   `<ScrollFoot>`; background `Palette.page` on a phone, above the tab
   bar, and `Palette.canvas` on iPad, the web's ≥1000px `--canvas`; shown
   for a new check-in or when dirty): form error line (alert icon) if any; `Cancel` (new) / `Discard`
   (existing) and `Create check-in` / `Save changes` (busy `Saving`).
   Save: validate (`validateDraft`; focus and scroll to the first error in
   order name, trackers, times, days, window), then `createCheckin` /
   `updateCheckin(id, …, paused)`, `setCheckinDevice(id, deviceFromDraft)`,
   `setTrackerPrompt` for each changed question, then toast `Created the
   {Name} check-in.` / `Saved the {Name} check-in.` and pop. Store refusals:
   `Your check-ins haven’t loaded yet. Try again in a moment.`; `You have 32
   check-ins, the most there can be. Delete one to make another.`; `This
   check-in was deleted, on this device or another, so there’s nothing to
   save it to.` The store's own toast for a space tracker: `Trackers in a
   private space can’t be in a check-in.`

Leave guard: while dirty, intercept back (custom back button + swipe-back
disabled via `.navigationBarBackButtonHidden` + own button, or
`.interactiveDismissDisabled` analogue) and tab switches: a sheet titled
`Create this check-in?` / `Save your changes?`, message `It isn’t made yet.
Leaving now throws it away.` / `Your changes to the {Name} check-in aren’t
saved yet.`, buttons `Discard` / `Create` / `Save` (busy `Saving`), close
`Keep editing`. On a failed save from the guard, stay and focus the first
error.

### 7.2 Writes

The record holds only the shape (D-1): `{ name, trackers (public URIs, max
64), schedule: { kind, count, period?, days? }, paused }`; clock times and
the random window only on the device (`CheckinDevice`, UserDefaults keyed by
DID `tracker-checkin-device-{did}`), never the PDS. Questions go to each
tracker's `prompt`.

### 7.3 Accessibility

Each section heading is a header; the Move buttons and the steppers are
≥44 pt; errors are announced and focus moves to the field; the guard sheet
returns focus to the field with the error.

### 7.4 Reminders on iOS (replaces web push)

The web sends times to a backend that sends web push (P6.3). **Natively,
schedule local notifications on the device** (`UNUserNotificationCenter`):
times never leave the device (D-1 holds without exception), no server or
VAPID keys, and it works offline. Recommended; flag to the owner (open
questions).

`RemindersSection` (port of `Reminders.jsx` with the native states):

- One switch (`Toggle`, label `Remind me on this device`) with its state
  line under it and, while it can be used, one privacy sentence. Native
  privacy sentence: `Reminders are set on this device. Their times stay
  here.` (replaces `Reminders send this check-in’s times and time zone to
  this app’s server, not to your public records.`; owner to confirm).
- States (TrackerKit `ReminderRow`, the native subset of `reminderRow`):
  - check-in kind can't remind (`anytime`, `count`): disabled, `Only
    check-ins at set times or random moments can remind you.`
  - `times` with no time on this device: disabled, `Add a time on this device
    first.`
  - the edits waiting for Save would end it: append ` Saving turns this
    check-in’s reminder off.`
  - notifications denied in Settings: disabled, `Notifications are off for
    this app. Allow them in Settings, then turn this on.` plus an `Open
    Settings` link (`UIApplication.openNotificationSettingsURLString`).
  - not determined: on, `iOS will ask to allow notifications.` (the first
    toggle requests `.alert, .sound, .badge` authorization).
  - pending (new check-in, or unsaved schedule change): `Turns on when you
    save.`
  - on: no line. Off: no line.
  - Drop the web-only states (`ios` home-screen, `unsupported`,
    `unconfigured`, `checking`, `unreachable`, `offline`).
- Announce what a toggle led to: `Reminders are on for this device.` /
  `Reminders are off for this device.` / the pending or blocked words.

`ReminderCenter` (app, 03 §2.9; 00 §5 renames this file's
`ReminderScheduler`; the moment maths in TrackerKit `LocalReminderPlanner`).
C-12 settles the plan and 03 §2.9 holds it; this file keeps the states and
the copy:

- For each check-in with `remind == true` on this device: a one-shot
  `UNCalendarNotificationTrigger` for every moment, `times` and `random`
  alike (`random` the same seeded moments the app computes,
  `randomMinutes(id, date, count, window)`, the LCG seed in
  `utils/checkin.js`, so a notification fires exactly when the hero says a
  moment came), over a 7-day horizon, the earliest 60 kept.
- Paused moments (`paused`, `pausedUntil`, `pauses`) and finished
  occurrences are skipped at plan time.
- Identifier `checkin.{id}.{date}.{n}`, thread `checkin-{id}`, `userInfo`
  the web payload with `url` (`/check-in/{id}`); when an occurrence
  finishes, remove its pending and delivered requests. Re-plan on launch,
  foreground, `app.ethogram.refresh`, a check-in save, a pause, a
  finish, a time-zone change (`NSSystemTimeZoneDidChange`) and a
  permission change.
- Content (I-5): title `Reminders.notificationTitle(name)` (`Time for your
  evening check-in`, the web push's), an empty body, category `CHECKIN`
  with actions `Start` (foreground, opens `/check-in/{id}`) and `Later`
  (dismiss). `interruptionLevel = .active`. Never put tracker answers or
  notes in a notification.
- Tap routes in-app through `AppRouter` (a form's leave guard still asks).
- `remindsHere(checkin, device, remindersLive)` (Home's and the flow's
  "This device will remind you", §3.1) = switch on **and** authorization
  granted (`.authorized`, `.provisional`, `.ephemeral`) **and** eligibility
  `ok` **and** requests actually pending (C-12). This is the iOS form of the
  web's `useRemindersLive` (push supported, server set up, permission
  granted): the server and support conditions have no native counterpart.
  The web's offline state for the switch (`You’re offline, so this can’t
  change now.`) is web-only too: local notifications need no network.
- Sign-out removes all requests and that account's device settings (when
  it carries on as the next account, that one's are planned: below).
- **Several accounts** (P9.1). Reminders follow the account you're in: the
  plan reads only the active account's check-ins and device settings, so a
  switch or a carry-on (§2.1) removes every pending and delivered
  `checkin.*` request and plans the new account's (`ReminderCenter`'s row
  of 02's account-change hub: `removeAll()` at `leaving`, `apply` at
  `arrived`; 03 §3.9); the account left keeps
  its device settings (keyed by DID, 02's `CheckinDeviceStore`), so
  switching back plans its reminders again. Signing out of another account
  forgets its device settings (02's `forgetAccount`) and has no requests to
  remove. A tapped reminder therefore always opens a check-in of the
  account you're in. This differs from the web, where one browser's push
  reaches only the account that last turned a reminder on (spec §10.32):
  local notifications have no per-endpoint owner to move. C-197.

---

## 8. The log sheet (`screens/log/*`, D4b; `openLogSheet`)

Opened with `OverlayCenter.openLogSheet(trackerUri:, date:, rkey:, edit:)`
from Home's `Log`/`Log something`, a one-tap `Log`, a tracker page's foot
and History's Edit, Trackers' rows, a `…/log` permalink, and App Intents.
Sheet on phone (as tall as its content), centred form sheet on iPad (520 pt).

**Midnight (iOS, 2026-12-25).** Something typed keeps the day it was typed for:
a sheet open on Today when the day turns says Yesterday and logs there. One
with nothing typed moves to the new day, and a press that lands on the turn
shows the new day and waits for another. The web keeps it on its day too
since 25 December 2026 (`LogSheet.jsx`, `trackerPageLog.js#keptDay`).

### 8.1 No tracker yet: the picker

- Title `Log something`, description `Pick a tracker.` (no description when
  the picker has nothing to offer and says why below).
- List `Trackers` of every tracker that takes an entry by hand
  (`loggableTrackers`: not archived, not connected, not a project): RowIcon +
  glyph, name, reading (`boardTiles.rowReading(t, entries, { now })`;
  Swift `BoardTiles.rowReading(t, entries, now:, viewer:, cal:, locale:)`,
  05 §3.3, the sheet's minute `now`); tap picks it. Books and
  Films (P10, D-31) are connected trackers, so the picker leaves them out
  (their records are written through their own sheet: the one tap, §3.5,
  and the tracker's page, 12); an account whose only live trackers are
  Books and Films reads `itself` below (`Your books and films are added on
  their own pages, …`), and the log sheet opened on one says
  `refusalFor`'s words (§8.2): `Books is kept in Bookhive. Add a book on its
  page.`, `Films is kept in Popfeed. Log a film on its page.` (05 §2.6;
  nothing in the web opens the log sheet on one). Picking
  swaps the picker for that tracker's step, and the row that had focus goes
  with it, so focus moves into the step once it has drawn: to its input
  (an amount, a count, a rating, a yes/no, a journal's words), else (a
  refusal, a session, a form, a match) to the sheet, so its new title is read (the p618 fix,
  shipped; on iPhone the touch rule of §2.17 holds for a text field).
- Why it is empty, `pickerEmpty(trackers, failed:, unloaded:)` (a private
  helper in `LogSheet.jsx`; port it beside the sheet), first that applies:
  `''` when something can be picked; `failed` (`store.status == .error`);
  `unloaded` (ready, offline, and this device never read the account: no
  `settledAt`, no `loadedAt`, no trackers and `!checkinsKnown`); `itself`
  (live trackers exist but each logs itself, is a project, or is Books or
  Films); `archived`
  (trackers exist, all archived); `none`. While the first load is still out
  (ready, never read, online) the list shows three skeleton rows (`Loading
  your trackers`). The words (`emptyWords`, exact):

  | Reason | Line | Foot |
  |---|---|---|
  | `failed` | `Your trackers didn’t load. Check the connection and try again.` (offline `Your trackers didn’t load. They load when you’re back online.`), drawn with the alert icon and announced once (a status filled 60 ms after it mounts), again after each Try again that fails (`LoadRetry.attempt`) | `Cancel` + online `Try again` (full, busy `Loading`; when the list lands focus goes to its first row, else the sheet) |
  | `unloaded` | `Your trackers haven’t loaded on this device yet. Connect once to load them.` | `Cancel` |
  | `archived` | `Your tracker is archived. Unarchive one to log it here again.` (one) / `Every tracker is archived. Unarchive one to log it here again.` | `Cancel` + `See archived trackers` (full) → close, Trackers with the archived section open |
  | `itself` | `Your trackers log themselves, so there’s nothing to log by hand.` (no projects) / `Your projects are ticked step by step on their pages, so there’s nothing to log here.` (all projects) / `Your books and films are added on their own pages, so there’s nothing to log here.` (all Books or Films) / `Your trackers log themselves, or are kept on their own pages, so there’s nothing to log here.` (some of them) / `Your trackers log themselves, or are projects ticked on their pages, so there’s nothing to log by hand.` (`pickerItselfWords`, in this order) | `Cancel` + `New tracker` (full, plus) |
  | `none` | `No tracker takes an entry by hand yet. Make one, then log it here.` | `Cancel` + `New tracker` |

  Vectors (node at HEAD, the helpers run as written): no trackers and
  `failed` → failed · `unloaded` → unloaded · one archived → archived, `Your
  tracker is archived…` · two archived → `Every tracker is archived…` · one
  connected → itself, `…log themselves, so…` · one project → itself, `Your
  projects are ticked…` · a connected one and a project → itself, `…log
  themselves, or are projects…` · none → none · a loggable one (even with
  `failed`) → `''`.
- **Over the list**, when something can be picked: a card row `Log in your own
  words`, `Ran 5k, slept badly` (§8.1a).

### 8.1a Log in your own words (iOS only; 22 §11.1, C-316)

A note about the day, read into a line for each tracker it is about, which the
person goes over before any of it is logged. Two steps in the log sheet
(`LogWordsView`); nothing is written before `Log`.

1. **The note.** Title `Log in your own words`; a text area `What did you do?`
   that takes the keyboard, its example `Ran 5k, slept badly`, at most 500
   characters (`IntelligenceService.longest`). Foot: `Back` (to the trackers)
   and `Find the trackers` (off while it is empty, busy `Reading it`). Under
   the field, only where the person could do something about it or wait: `Turn
   on Apple Intelligence in Settings for longer notes than these.`, `Apple
   Intelligence is still getting ready on this iPhone.` or `Apple Intelligence
   doesn’t read notes in Dansk yet.`
2. **The lines.** Title `Log these?`, the suggestion note when the model wrote
   them (22 §11.0), then a checkbox row a log, ticked: the tracker's name,
   `5 km · today`, and under it what the day has already (`Today has 3 km
   already. This adds to it.`) or why it can't be logged as it is. One that
   can't has no tick. `Change` (VoiceOver `Change Run`) opens its answers to be
   typed over, one field each, a form's every column among them, and `Today` or
   `Yesterday`; `Done` closes it. A line that can't be logged opens so by
   itself. Under the lines, what wasn't read: `Not logged: “call mum”. No
   tracker matches.` with `New tracker` (opening it on those words), or `It
   doesn’t say what to log for Run.` With nothing read at all: `Nothing here
   matches a tracker.` Foot: `Change the words`, which keeps them, and `Log 3`
   (`Tick one to log it.` with none).

`Log` writes each ticked line through the log sheet's own store calls, then
closes with the toast `Logged 3 entries`. One the store refuses says why, as it
does from the sheet, and is the only one left listed. The lines are read again
as the store or the day moves on, so nothing is logged as it stood before.

### 8.2 A tracker picked

Head: leading RowIcon + glyph; title (`sheetHeading`): `Log {Run}`, `Rate
{Mood}`, `Add a note to {Garden log}`, `Write in {Journal}`, `Pick one for
{Word}`, `Add a session to {Reading}`, a workout (P8.5) `Log a {noun}` (`Log
a run`, `Log a swim`; 05's `trackerPageLog.js#sheetHeading`, through its
private `titleFor`), editing `Edit
{Name}`; description the tracker's head figure (`This week: 14.1 of 20 km`).
The sheet's model takes `partsState` (02) in its context, so a figure over
a private column waits for the parts as the page's does.

Refusals (`refusalFor`): archived `{Name} is archived. Unarchive it to log
again.` (foot `Close` + `Unarchive` in the label solid → `toggleArchive`);
connected `{Name} logs itself from {source}, so there’s nothing to log by
hand.` (`Close`); project `{Name} is a project. Tick its steps on its page.` +
`Open {Name}` (`Close`); gone `This tracker is gone.` (`Loading the
tracker…` while not ready; title `Log something`, no description, no
leading icon; foot `Close`). Each foot `Close` follows 10 §9.7's rule for
a foot `Close` beside the ×: the head's × stays (the web's sheets all show
it), both are named `Close` and both close the sheet, and the foot's
carries `.keyboardShortcut(.cancelAction)` while the × then carries none
(Esc has one owner). The foot's `Cancel` on the picker and on a tracker's
input carries it the same way.

Body, top to bottom:

1. Day: editing → the day's line (`Saturday 17 October`, `longDay`); else
   `DayPicker(day:date:range: ...today, dateHint:)` (10 §9.4), its `day`
   bound to TrackerKit's `DayChoice` (05's `TrackerPageLog.swift`; the app
   declares none, C-25): chip radios `Today` · `Yesterday` · `Pick a day`
   (the last adds a `DatePicker` `Which day` in `...today`, the web's `max`;
   hint `Pick a day up to today.` while `.pick` gives no day,
   `TrackerPageLog.logDate(for: .pick, picked:, now:, cal:) == nil`, the
   web's `day === 'pick' && !date`). The chip starts on the choice for the
   day the sheet was opened for (`TrackerPageLog.dayChoice(for:now:cal:)`;
   `.today` with none), and the picked date on that day when the choice is
   `.pick`, else on yesterday; the entry's day is
   `TrackerPageLog.logDate(for:picked:now:cal:)`.
2. The input by `logKindOf`:
   - amount: `AmountInput` on the page surface in the label colour, picks
     (the first three presets of any op + the sum-goal reaching pick
     `reaches 20`, in ADD mode on today only, unless a preset already equals
     it), sorted by value, format to the step's decimals, no inline Log;
     hint: `{Today|Yesterday|That day} has
     {5 km} already. This adds to it.` (ADD) / `… Saving changes it.`
     (SET, not when editing). **ADD only for an amount** whose goal is a
     `reach` with `aggregation: sum`, and never when editing from History;
     everything else SETs the day (`amountPlan`). Start value: ADD → what is
     left of the goal this period (when > 0), else the last logged value,
     else the first pick, else 0; SET → the day's value, else the last
     logged value, else the first pick, else 0; clamped to `entry.min/max`.
     **Measured** (P8.1; 05's `amountPlan` → `measuredPlan`): the same plan
     in display numbers in the viewer's unit at the dimension's places
     (`decimals`: km keeps 2, so `5.23` stays `5.23` though the picker steps
     by 0.1); whether a goal is left is decided on record numbers; each
     pick, the day's value and the start carry the stored integer they came
     from (`stored`, `existingStored`, `initialStored`), and the reaching
     pick writes exactly the target less what the period holds. Vectors
     (check-checkin-flow at `ddecb23`, a 20 km weekly sum with 14.1 km
     logged): plan `add`, start `5.9`, step `0.1`, 2 places, unit `km`,
     target `20`, left `5.9`, start stored `5900000`; the label `Log 5.90
     km`; another day's hint `Yesterday has 6.10 km already. This adds to
     it.`; imperial `Log 3.67 mi`. The write (`numberWrite`): ADD writes the
     pick's or the start's stored integer when the typed text reads the
     same, else 07's `storedDelta` (typed `1` mi adds `1609344`); SET goes
     through 07's `typedToStored` with the plan's seeds (a stored `5230000`
     opens on `3.25 mi` imperial and, saved as shown, stays `5230000`;
     typed `3.3` mi writes `5310835`).
   - count: `CountInput` with `of {8} {glasses}` target, picks; always SET,
     so its hint is `… Saving changes it.`; it starts at the day's value
     **plus one step** when the day already has one (so a tap on Log counts
     one more), else at one step (`entry.step`, default 1).
   - rating: `RatingInput` (≤7 options, digit keys on; else a pick grid of
     up to 6 columns) labelled `How was {Mood}?` (the name as typed,
     `it` without one; options min..max, at most 11, a missing word shows the
     number); hint `{Today|That day} is rated already. Saving changes it.`
   - yes/no: `YesNoInput` with `Done` / `Not done`, labelled `Did you do
     {name}?`; hint `{Today|That day} is logged already. Saving changes it.`
   - note/composer/choice: `JournalBody` (§8.3).
   - form (dataset; a workout's body is §8.4): the repeat button
     (secondary, new rows only, when the
     tracker has a last session) fills the form from the last session's
     first row and names it (`repeatWords`, the p618 fix as shipped): `Same
     as {Thursday}` for a one-row session; with several rows `Same as
     {Thursday}’s {Squat}` (the first row's naming field: its text or
     choice), else `Same as {Thursday}’s first row` (a workout's `Same as
     Thursday’s first run`). The row it filled from is kept as the draft's
     seed (`draftSeed`, also History's edited entry), so a measured cell left
     as it read writes its stored figure back. Vectors (node, the
     helper run as written, last session on Thursday): one row → `Same as
     Thursday`; two rows starting with Squat → `Same as Thursday’s Squat`;
     two rows, the first unnamed → `Same as Thursday’s first row`. One
     control per field
     (toggle → checkbox; text → field with `required` note; choice/rating →
     segmented picks ≤6, else a menu with `Not set`; numbers → decimal field
     with unit, a measured column's the viewer's, 07's `figureUnit(tracker,
     field:)`), missing required → `Fill in {Reps and Weight} to log this
     row.`, one that can't be read → `{Weight} needs a number, like 12 or
     7.5.` (two: `Reps and Weight need a number, …`), both → the two
     sentences (04's `rowNeeds`), photos (new rows only; §8.3) or, in a space, `Photos can’t go in
     a private space yet.`
     **A locked column** (P8.3; 08's `usePrivateInputLocks(tracker, entry)`):
     a private column whose value can't be written here is a read-only
     field, still focusable, read as dimmed, its reason as its one hint line
     (08's `PRIVATE_LOCK_WORDS`, as §4.5), a measured one keeping its unit.
     It shows what the row holds (`heldText`): editing, the stored value
     (`Yes` / `No` for a toggle, a rating's word, else the value as text);
     a new row, nothing. The required check and "anything to save" skip it
     (08's `unlockedDefs`); a new row logs nothing of it (`withoutLocked`);
     an edit, seeded from the joined row so you see your private values,
     passes it on whole for the store to keep where it already is. When the
     locks change while the sheet is open (the parts were read, spaces came
     back), or the edited row changes in the store (joined with its part), a
     locked column shows what the row holds (the edited row's value as the
     store holds it now; empty on a new row), and one that unlocks takes
     the edited row's value, its seed moving to that row for those keys
     (08's `heldDraft` with the keys that were locked, `seedWith`), so an
     edit never saves it blank; on a new row it stays empty. The same
     applies to a workout's body (§8.4), which shares the sheet's draft.
   - session (time): `Start` and `End` time pickers (minute steps), the
     duration line `{1h 06m}` (`0m`) + ` · past midnight, so it counts on the
     day it started`, category picks (tap again to clear). Seed: the session
     being edited, else the last half hour.
   - match (game): `Result` picks `Won` / `Lost` / `Drew` (when the game has
     a result), `Against` (optional; versus), `Your score` / `Their score`. A
     score that doesn't read holds the save, `A number, like 12 or 7.5` under it,
     and so does theirs without yours, `Fill in your score too` under yours.
3. `Note` field (not for journals or matches), placeholder by kind: session
   `What was it?`, amount/form (a workout's too) `How did it go?`, else
   `Anything to add?`, max 3000; described by the privacy line.
4. The one privacy line (`privacyFor`): `{Run} is public, so this {entry and
   its note | entry | entry and its photos | match} will be too.` / `{Name} is
   off your profile, so this {entry} is too. It can still be looked up.` /
   `{Name} is in a private space, so only its members can ask for this
   {entry}.` + not-encrypted sentence. A form whose columns have a
   visibility of their own (P8.3) names them first and the tracker's word
   goes to the rest, then the not-encrypted sentence when a column is kept
   in the private space (05's `trackerPageLog.js#privacyFor`; check-trackers
   at `ddecb23`, 810 of 810): `Calories is off your profile but can still be
   looked up, and Heart rate is kept in your private space. The rest of this
   entry and its note will be public. {notEncrypted}` · an unlisted form
   `Heart rate is kept in your private space. The rest of this entry is off
   your profile and can still be looked up. {notEncrypted}` · only an
   off-your-profile column `Calories is off your profile but can still be
   looked up. The rest of this entry and its note will be public.` · four or
   more `Four columns are kept in your private space. …` · no column
   visibility, or an unlisted form whose only choice is unlisted: the
   tracker's sentence as before.
5. Error line (alert icon): the thrown message or `That did not save. Try
   again.`

Foot: `Cancel` and the primary in the label solid (`logLabel(…, tracker:)`):
`Log {5.9 km}` (a measured amount at its unit's places, `Log 5.23 km`, `Log
3.25 mi`), `Set to {6 glasses}` (a set over an existing day), `Log {Good}`,
`Log done` / `Log not done`, `Log {45m}`, `Log the match`, `Log the row` /
`Save the row` (a workout `Log the run` / `Save the run`), `Log it`; `Save …`
when editing; busy `Saving`; disabled until it
can save (`canSave` rules: a rating or yes/no picked; an amount finite (ADD
needs > 0); a journal under four photos; a form with a field outside the
locked columns, or a workout's moving time typed so it doesn't read (the
button stays live so pressing it says why); a match with a
result or a score; a session with a span or an untouched edit). A
workout's save refused for its moving time focuses that field and writes
nothing.

Writes and their toasts (success, 2.5 s, then close):

| Kind | Call | Toast |
|---|---|---|
| amount/count | `numberWrite(plan, date, real, note)` → `logNumber(op: add|set)` or `editDay` (SET over an existing day) | `Logged {5.9 km} of {Run}` / `Saved …` (the label's figure, also after `Set to`) |
| rating | same (set) | `Logged {Good} for {Mood}` / `Saved …` |
| yes/no | same (set 1/0) | `{Name} done` / `{Name} logged as not done` |
| (all four number kinds) | | plus `, {Saturday 17 October}` (`longDay`) when the day isn't today |
| journal | photos up first (NET), then `addListEntry` / `editListEntry` (images kept/removed/added) | `Added to {Name}` / `Saved the entry` |
| form | `images.upload()` then `addRow` (the locked columns dropped) / `editRow` (whole), each through `draftToFields(defs, draft, tracker:, seed: draftSeed)` | `Logged {Name}` / `Saved the row`; a workout `Logged a {noun}` / `Saved the {noun}` (`Logged a run`, `Saved the run`) |
| session | `addTimeEntry(sessionTimes(date, start, end))` / `editTimeEntry` (times only when touched) | `Logged {45m} of {Name}` / `Saved the session` |
| match | `logGameSession(t, { rounds, opponent, result, date })` | `Logged a match of {Name}` |

**The sum-goal rule** (decided by the owner, 2026-10-20; spec §6 "Amounts
outside a check-in" and §5): outside a check-in an amount on a tracker whose
goal adds up (a `reach` with `aggregation: sum`) is ADDED to the day (`This
adds to it.`); every other number SETS the day (`Saving changes it.`);
editing a day from History always sets; the check-in's amount card asks
about the day, so it always writes the day's total. Port both as they are;
the rule stays in one TrackerKit function (`AmountPlan`).

**Units while the sheet is open** (P8.1): the plan is read in the viewer's
system and recomputed when it changes. If the system changes while the
sheet is open (another device's choice brought in by a resync), a held
measured figure moves into the new system through its stored integer, never
re-read as typed: an amount through the old plan's seeds (ADD: a delta, the
difference from zero, so an affine unit such as °F moves a true step; SET:
`typedToStored`), a form's measured cells through the draft's seed
(`amountInSystem`, a private helper in `LogSheet.jsx`, and
`dataset.js#draftInSystem`; port them beside the sheet). The note and everything else stay as typed.

### 8.3 The journal composer (`JournalBody.jsx`)

- `choice`: `Pick one` picks (the vocabulary + `None`; a menu past
  `SELECT_AT`), or `No words to pick from yet. Add them in its settings, or
  write a note.`
- `Title` (optional, lexicon max).
- `choice` → a one-line `Note` (optional, placeholder `Anything to add?`);
  else `Entry` text editor (6 rows composer, 4 note; placeholder `What
  happened?`; focused on open for note/composer).
- Blocker on save (shown after the first press): choice `Pick one, or write a
  note.`; others `Write something to save.`
- **Photos** (optional; group described by its line): kept photos (thumb,
  `Photo` / `Photo 2 of 3`, alt or `No description`, a `Remove`/`Keep`
  toggle button; Keep waits at four), new photos (thumb, `Describe new photo
  {n}` field, placeholder `What it shows`, `Remove new photo {n}`), and `Add
  photos` / `Add another photo` → **`PhotosPicker`** (multi-select, images
  only, up to the room left; HEIC converted). Line: `Up to 4, each with a
  few words for anyone who can’t see it.` / `{n} of 4. Room for {k} more.` /
  `{n} of 4. That is the most an entry holds.` / `{n} of 4. Remove one to
  save.` / offline `New photos need a connection. You can save without
  them.` / space `Photos can’t go in a private space yet.` Over-picking toasts
  `Up to 4 images {an entry|a row|a run}.` (a form's noun, a workout's its
  sport's: `a {noun}`); a form's offline line under its photos is `Photos
  need a connection. You can save this {row|run} without them.`; an upload attempted offline throws
  `Images need a connection. Remove them or reconnect.`
- Images are resized on device (long edge ≤ 2048, ≤ 950 KB JPEG) by the app's
  `ImagePrep` before `uploadBlob` (NET). As built, `Add photos` is a menu
  (`Choose photos`, `Take a photo`) where the device has a camera, as a phone's
  browser offers for the web's file field; `NSCameraUsageDescription` is "Takes
  the photos you add to an entry." (00 §2).

### 8.4 A workout's body (`LogBodies.jsx#WorkoutBody`, P8.5)

A workout (`sportOf(tracker) != nil`) is a form logged in its sport's words;
its row is a form row (`addRow`): it asks no start time, and the log sheet
never carries a route (only an import writes one, 09). Body, top to
bottom, under the day (§8.2 item 1):

1. The repeat button (as a form's, §8.2), `Same as Thursday` /
   `Same as Thursday’s first run`; it fills from the last session's first
   row, the locked columns staying empty.
2. A grid of the workout's columns in its own order (09's
   `orderedColumns`: Distance and Moving time first, then the others it has
   on), two to a line at every size (phone and iPad alike: two equal
   columns). Number and duration columns (and one with no type) take one
   cell; any other type (text, choice, rating, yes/no: another client's)
   takes the whole line.
   Distance and the other measured columns are typed in the viewer's unit
   (a swim's or a row's `m` or `yd`, 07's `SPORT_DISTANCE_UNITS`).
3. **Moving time**: one text field labelled `Moving time`, placeholder
   `h:mm:ss`, no autocorrection, taking `h:mm:ss`, `mm:ss` or minutes (04's
   `dataset.js` reads and writes it, so the row stores whole seconds; an
   edit opens on its clock, `52:10`, `1:02:05`). Its error (04's
   `movingError` → `Moving time needs h:mm:ss, mm:ss or minutes.`) shows
   under it once the field has been left or a save tried; a refused save
   focuses it. Locked: a read-only `Moving time` field showing the edited
   row's clock (empty for a new row), the reason as its hint.
4. Missing required (alert): `Fill in {Label} to log this {noun}.`, the
   labels as written joined with ` and ` (`… to log this run.`); a figure that
   can't be read, `{Distance} needs a number, like 12 or 7.5.` (`rowNeeds`). No
   workout column this app makes is required, so the first shows only for a
   required column another client added.
5. Photos (new rows only), the noun the sport's: `Photos need a connection.
   You can save this run without them.`; over-picking toasts `Up to 4 images
   a run.`
6. Then the sheet's note (`How did it go?`), privacy line and foot as §8.2:
   `Log the run` / `Save the run`, toasts `Logged a run` / `Saved the run`.

---

## 9. First run (`screens/onboarding/*`, D0a, D0b)

Shown by the gate (`.onboarding`) as the whole window, or replayed from
Settings / the empty Trackers state (`OnboardingStore.open()`); it latches
itself open on appear so the gate can't swap it out while seeding.
`FirstRunModel` (app) holds every answer so Back/Next never lose anything.

Steps: `ideas` → `health` (native, C-95: 25 §3.1 draws it, shown only
where Apple Health is available and a pick that isn't a tracker yet maps to
a first-run Health preset, every box off) → `you` (shown when you have no
custom profile, or there is a pending invite, or it was already visited) →
`setup`. Count `{i} of {n}`, counting `health` only when it is shown.

Chrome:

- Phone: a top row with the brand mark (step 1) or `‹ Back`, then the sync
  words while there are any, then `1 of 3` and `Skip` (accessibility `Skip
  setting up. You can do it later from Settings`; busy while skipping); a
  fixed bottom foot (rule on top), placed with `.scrollFoot(hint: step)` on
  the step's scroll view (10 §6.5; #176's `<ScrollFoot hint={step}>`,
  background `Palette.page`): the step fades into it while it runs on
  under it, and the scroll indicator flashes when a step opens (the web's
  arrow is not drawn). The sync words sit in the row while they
  fit whole between the mark (or Back) and the count, and on a line of their
  own under the row when they don't (`useSyncFit`, the p618 fix as shipped:
  spec §10.5's top right, so they never push the title down; the web's own
  row changed on 2027-01-01, web spec §10.66: it carries the segmented
  progress, its sync words are always on their own line and `useSyncFit.js`
  is gone there, which the app doesn't follow, 00's I-160), never cut
  short: one `SyncStatusView` kept in one place in the hierarchy (moving it
  would recreate it and lose a pending connection announcement), placed by
  a `ViewThatFits` over the row's two layouts. They follow `SyncWords.shown`
  (§2.6).
- iPad: the light `FocusBar` (`Skip` + `Esc`, title `Welcome`, `1 of 3`)
  over one centred surface panel on the canvas, the foot at the panel's
  bottom (still pinned while the panel runs on under it:
  `.scrollFoot(background: Palette.surface, hint: step)`, the panel's
  surface, as the web's ≥1000px foot is); Back in the foot as an outline
  button; the sync words centred under the bar.
- The scene's title is `Welcome` (§2.3).
- Next and Back change the step with a step transition (`stepTransition`:
  a fade-through with a slide the way it goes, the bar and the foot
  crossfading; §2.18, 10 §5.5; none under Reduce Motion). Each new step
  scrolls to top and moves VoiceOver focus to its title.
- Where it ends: a first run that opened on a link (the address the sign-in
  returned to, query included: a public page's bar, a universal link,
  §2.15; `returnPathFor(path + query)` taken once when it appears, and only
  when the account looks new, `looksFirstRun`) ends on that link instead of
  Home, and `First check-in` opens the check-in over it, so leaving the
  check-in lands there. A replay ends on Home.

### 9.1 Step 1, ideas (D0a)

- Title `What would you like to keep track of?`, lede `Pick a few to start.
  You can change any of it later.`
- Chips (`ChipToggle`, multi-select, `.isToggle`): `Running`, `Water`,
  `Mood`, `Reading`, `Sleep`, `Meditation`, `Workouts`, `Steps`, `Weight`,
  `Journal`, `Stretching`, `Gardening`, `Guitar practice`, `Coffee`,
  `Bluesky posts` (note `counts itself`), plus any typed ones. On a replay,
  ideas already tracked are disabled with the note `tracking`.
- **`From your other apps`** (D-45, C-314; `FirstRun.jsx`, 05's
  `AppSuggestions`), over the chips: `Each counts itself, from records already
  in your account.`, then up to three choice cards with a tick, each the
  tracker's emoji on its colour, its name, and what is there: `Songs played`,
  `214 in the last 7 days · teal.fm`; `Books`, `9 finished in the last year ·
  Bookhive`. `Show 2 more` shows the rest; a picked one is never folded away.
  None is ticked for you, and one a tracker already counts isn't offered. The
  read (02's `readOtherApps`, held for five minutes) goes on beside the page:
  with none, a failed read or no connection there is no section, and one that
  lands after picking has begun goes under the field instead, so nothing moves
  under a finger. An idea of the same name (`Songs played`) leaves `More
  ideas` while it is offered here.
- `Something else? Type it` field (plus glyph, max 64, submit label
  `.done`) with an `Add` button while it has text: words naming an idea on
  the page press that chip; words for something already tracked say `You
  already track {Water}.`; else a new yes/no idea named with the first
  letter capitalised.
- `More ideas` disclosure (meta `by interest`): one group per persona
  (`ideaGroups`), each a heading and chips.
- Foot: (with nothing picked after Next) `Pick one or more to go on, or skip
  for now.`, in a status line that is always there (empty until then) so
  its words are announced when they arrive; the count `4 picked` /
  `Nothing picked yet` (status); `Next`.
  Next also adds what is still typed in the field.
- **Native addition (Foundation Models):** for typed words, when the model is
  available, map the words to a tracker shape instead of always a yes/no;
  the chip shows the plain kind word as its note (`an amount`, `a count`, …
  spec §2.6 words). Fallback: today's yes/no (`customIdea`: the words with
  the first letter capitalised, id `custom:{lowercased words}`, slot
  `evening`, a `number`/`toggle` preset). Valid Swift for the shape (app
  target only: `FoundationModels` does not exist on Linux, so nothing here
  goes in TrackerKit):

  ```swift
  import FoundationModels

  @Generable struct IdeaShape {
      @Generable enum Kind { case yesNo, count, amount, rating, timer, notes }
      var kind: Kind
      var unit: String?
      @Guide(description: "The check-in question, one short plain sentence ending in a question mark")
      var prompt: String
  }
  ```

  (22-foundation-models.md §11.2 replaces `IdeaShape` with its broader
  `TrackerIdea`; see the verification log.)

### 9.2 Step 2, how friends see you (`ProfileStep.jsx`)

- Title `How friends see you` (or `An invite` when only the invite asks);
  lede `Your name and picture show beside what you share. You can change them
  any time in You.`
- Probing the Bluesky profile (NET): `Checking for your Bluesky profile`;
  failed: `Couldn’t check for your Bluesky profile.` / `You’re offline, so
  your Bluesky profile can’t be checked.` + ` What you type here is saved,
  and anything you leave blank still comes from Bluesky.` + `Try again`
  (online; retried automatically on reconnect).
- With a Bluesky profile: a row with its avatar, name and `@{handle} on
  Bluesky`; three `ChoiceCard`s: `Use Bluesky` / `Your Bluesky name and
  picture. A change there shows here too.`; `Import and edit` / `A copy for
  this app, yours to change.`; `Start fresh` / `Your own name and picture for
  this app. Anything you leave blank comes from Bluesky.`
- The editor (when not "Use Bluesky", or no Bluesky profile): avatar preview
  (76 pt) with `Choose a picture` / `Choose another picture` →
  `PhotosPicker`, `Remove` for a picked file, offline note `A picture needs a
  connection to save. The rest saves now and syncs later.`; `Name` (max 64,
  placeholder the Bluesky name in Start fresh); `About you` (optional, 3
  lines, max 256). The p618 finding was settled on Edit profile's side: it
  now uses these words (Picture, Choose a picture, About you; 13).
- The invite prompt (when `?ref=` resolved): the shared `ReferralPrompt`
  (settings file) `Did {Mira Okafor} invite you?` with its yes / no / follow.
- Privacy line: `Your profile is public, like a Bluesky profile.` or, with
  the invite open, `Your profile is public, like a Bluesky profile, and a yes
  to the invite is a public record that names who invited you.`; invite-only
  step: `INVITE_PUBLIC` (referrals copy).
- Foot: (iPad `Back`) `Next`.

### 9.3 Step 3, when (D0b)

- Title `When should we check in?`
- A grouped checkbox list (`Check-in times`, legend hidden): `Evenings` with
  a compact time picker (default `20:30`) and `Mornings` (`07:00`); a replay
  starts from the account's own check-ins at this device's time. Hint under
  them: `joinSentence`: `All four join the evening check-in. You can move any
  of them later.` / `Sleep and Weight join the morning check-in. The other
  four join the evening one. You can move any of them later.` / `No check-in
  for now. Each one logs in one tap from Trackers.` / `… {Bluesky posts}
  stays on Trackers.` A pick ticked on the `health` step is left out of the
  check-ins like `Bluesky posts` (C-95, 25 §3.1): `{Steps and Sleep} fill in
  from Apple Health, so they stay on Trackers.` / one pick: `{Steps} fills
  in from Apple Health, so it stays on Trackers.`
- **The areas line** (P8.4, D-27), directly under the times and before the
  privacy sentence, only when the picks make areas: 08's
  `areas.js#firstRunAreasLine(firstRunAreas(ideas), kept: ideas)`
  (natively `Areas.firstRunAreas(ideas.map(\.id))`, the kept idea ids,
  C-175; one area per area template two of the picks come from;
  Essentials alone, or one pick of a template, make none; a shared preset
  never counts toward two; Running and Cycling are never made here).
  Words (check-areas at `ddecb23`): `They go in two areas: Training and
  Reading.` · `They go in one area: Training.` · some picks in none: `Two
  of them go in one area: Training.` · no area, no line. Nothing else on this step names an area.
- When the step makes a check-in or adds to one (`FirstRun.checkinsLine(plan)`,
  web `firstRun.js#checkinsLine`; 2027-01-01: it was "when either is on", which
  said it with Books alone, where no check-in is made): `Anyone can see when you
  check in and what you skip. The times you set aren’t public.` With none,
  nothing. (On the web it is said in the words of the check-ins the step makes,
  some of which may be private there: I-148, I-153.)
- With picks: `Who can see each one` (h2), `Public puts it on your profile,
  like a Bluesky post. Off your profile keeps it out of the feed here, but
  it’s still public data, like an unlisted link.`; one row per pick: a
  label swatch, the name, a menu `Public` / `Off your profile` / `A private
  space` (accessibility `{Running}: who can see it`). They start as the account's trackers do
  (`store.defaultVisibility`: Public until it is changed). **A health one
  (05's `HealthData`, D-35) starts on nothing**: its menu reads `Choose`
  (`WhoSelect`, 10's `placeholder`), and every way to finish waits.
  `FirstRunState.stillToPick` is those not picked; a press of `Done`, `First
  check-in` or `Not now` with any counts in `stops`, writes nothing, and says
  so over the foot: `Pick who can see {Mood} to go on.`, `… {Sleep and Mood}
  …`, or past two `Pick who can see each one to go on.` (`whoNote`), read out
  by VoiceOver. `Skip` still leaves.
- **A private space** (C-315; spec §10.48) is the
  menu's third word where spaces work here (`FirstRun.whoChoices`), your own
  space only, and never for Books or Films, whose records are public in their
  own app. Where a row offers it, one line with a lock follows the list's
  words: `A private space keeps it to only you, and it can’t be moved out
  later.` and `SpaceCopy.notEncrypted`. Such a pick joins no check-in, and the
  sentence under the times says so: `{Mood} stays on Trackers: a public check-in
  can’t ask about a private tracker.` (On the web it makes its check-in private,
  D-50; the app has no private check-ins yet, I-148.) Where spaces stop working before Finish, its row is open again, never public
  because that is where it would have started.
- **Why Books and Films have two words** (2027-01-01), one line under the
  rows and before How far back, only where spaces work here and one of them is
  picked (`FirstRun.libraryLockLine(ideas, spaces:)`, web
  `firstRun.js#libraryLockLine`): `Books can’t go in a private space: it’s kept
  in Bookhive, where anyone can see it.` / `Films … it’s kept in Popfeed …` /
  `Books and Films can’t go in a private space: they’re kept in Bookhive and
  Popfeed, where anyone can see them.`
- **How far back** the picks from your other apps start, at the list's foot:
  `Books starts with everything already there, Songs played and Links saved
  with your last 30 days.` (`AppSuggestions.pastLine`).
- No `How your data works` disclosure any more (the web dropped it in
  P6.18: it said the same two facts again, one fact one place, and its "New
  trackers start here" could disagree with the pickers on a replay whose
  default is Public). `DataLevelsView` is the landing's alone (§10.2).
- Foot: with a check-in planned, `Not now` (secondary, busy `Setting up`) and
  the primary `First check-in` with a sub line `{4 questions}, about a
  minute` (`firstCheckin`: morning before noon, else evening); without one,
  `Done`.

### 9.4 Finishing and skipping

Finish (`First check-in`, `Not now`, `Done`), in order: **the private space**,
when a pick asks for one and there is none yet (`ensurePersonalSpace`, over the
network). Offline, or when it can't be made, Finish stops there with nothing
written and the step stays (`FirstRunState.privateSpaceOffline`): a pick is
never made public instead. Then the profile
(`commitOnboardingProfile`: nothing for Use Bluesky; only typed fields for
Start fresh; avatar upload NET best-effort; Import copies the Bluesky avatar
and banner refs); the trackers (`seedOnboarding` one at a time through the New
tracker producer, `seedItemsFor`, with the question as `prompt` and the
chosen visibility; never twice on a retry; a pick ticked on the `health`
step gets its `health` link and this device's entry, 25 §3.1; one kept in a
private space is made there; one from your other apps starts with its past
behind it, quietly: everything for Books and Films, the last 30 days for the
rest, 02 §2.11); **the
areas** (P8.4; 05's `firstRun.js#areaWrites(areas, uris, folders:, partSpace:
privatePartSpace())`, one write per area, each once: a retry skips a
template already done, keyed by template id to the folder's URI, a
replay's area recorded as done even when it had nothing to add). Its
members are the area's ideas' trackers in the template's order, a missing
one dropped, and one no area may hold dropped silently (a tracker in a
group's space, or one in the personal space unless `partSpace` is that
space); an area left with fewer than two is not written at all. A new one
through `createArea(name:, members:, quiet: true)` (no toast, no icon, no
description), or on a replay the area of that name (case and spacing
aside; `into`) extended with the
trackers it doesn't hold yet, `setAreaMembers(area, order + added)` from
`areaMembersOf(area).order`, where a tracker in the personal space is added
only when that area's part gate (`areaGateFor`) is `ready` and is otherwise
left out quietly rather than refused out loud (02, 08); the check-ins (`checkinWrites`:
create Evening/Morning `times` check-ins with `count: 1`, or extend an
existing one with the new trackers) and this device's times
(`deviceTimesWrite`), rescheduling an existing reminder; then
`completeOnboarding()`, then: with a check-in to open, the first check-in
(cover) over the page first run opened on (§9 "Where it ends"; on a replay,
or with no such link, over Home); else that link (Home on a replay or with
none).
Failure: toast `Couldn’t finish setting up. Your picks are still here, so try
again.` (error) and stay.

Skip (any step; Esc on iPad): with nothing to lose, `completeOnboarding()` at
once; else a confirmation `Skip setting up?` / `Your picks won’t be saved.
You can set up later from Settings.` with `Keep going` / `Skip`.

Everything is offline-first except the Bluesky probe, a picked picture, a
first private space and a suggestion's past.

---

## 10. The landing (`screens/landing/*`, signed out at `/`)

The signed-out root (`NavigationStack`); its scene title `Track anything in
your life` (the web's tab `Ethogram · Track anything in your life`,
§2.3). Recut as a board in P7.5 (#162, the owner's pick of five directions:
more shown, less said): the page is one board of a sample week's real
tiles, the headline its first cell, then a challenge's standings, and under
the board the one section of words, how your data works. The check-in hero,
the sample Mood card, the week ledger and the three sections of words are
gone (and with them `SampleMoodCard`).

TrackerKit `LandingModel.model(now:cal:) -> LandingScreen` (05 owns it,
05 §2.32.2; port of `utils/landingModel.js`) returns `{ moment, sample,
tiles, challenge }`:
`moment` is `landingMoment(now)`, the Sunday on or before the visit's day at
20:20 (so a Monday visitor sees the same whole week as a Sunday one);
`sample` is `buildLandingWeek(moment)` in the store's record shapes;
`tiles` is `[(tracker, model)]` in `LANDING_TILES` order (`Run`, `Water`,
`Stretch`, `Mood`, `Reading`, `Kitchen reno`, `Weight`, `Garden log`: one of
each way of keeping track), each model the board's own
`boardTiles.tileModel(tracker, entries, now: moment, ctx:)` (12's tile
model), with a trend's ` this month` meta shortened for the iPad tile
(`metaShort`); `challenge` is `LANDING_CHALLENGE` (Swift
`LandingSample.challenge(locale)`: its figures are in the reader's signs; name `Autumn
kilometres`, meta `Public challenge · 13 days left`, unit `km`, colour
`brick`, rows Jonas Berg 58.3 (rank 1), Mira Okafor 52.0 (2), You 47.6 (3),
fractions of the best, line `4.4 km to 2nd. Tonight’s run counts.`). The
view rebuilds it only when `moment`'s day changes. Vectors (node at HEAD,
Europe/London): now Sunday 18 October 2026 21:00, 19:00, and Monday 19
October 09:00 → moment Sunday 18 October 20:20; the tiles at that moment:
Run `bars` `14.1` `of 20 km`, note `5.9 km to go` · Water `ring` · Stretch
`boxes` `5` `day streak` · Mood `line`, off your profile, meta `Average
3.3 · not rated today` (short `Average 3.3`) · Reading `split` `4h 31m`,
caption `Fiction 59%` · Kitchen reno `steps` `5 of 9`, caption `Next:
Splashback` · Weight `trend` `71.4` `kg`, meta `−0.9 kg this month` (short
`−0.9 kg`), no colour (grey) · Garden log `quote`, meta `2 notes this week`.

### 10.1 Layout

Phone (compact), top to bottom, with a sticky bottom foot holding the way
in (`Create an account` secondary + `Sign in` primary at the large size, in
equal halves from 360 pt, stacked below that), placed with `.scrollFoot`
on the page's scroll view (10 §6.5; #176's `<ScrollFoot>` around
`WayIn`, background `Palette.page`), so the landing fades into it while it
runs on under it:

1. Top row: the brand (`Ethogram`, `AppInfo.name`), decorative.
2. An OAuth error (from a failed sign-in) in plain words with the alert icon
   (`signInErrorWords`), announced.
3. The board, two columns (10 pt gaps):
   - The headline cell across both columns, on the check-in ink
     (`--checkin`, the one dark surface, 22 pt side padding): `h1` `Track
     anything in your life, alone or with friends.` (the same words as
     `AppInfo.tagline`; the web types them in the screen, not from the
     constant); the second line `You own the data. Other apps can use it
     too.` (`LandingFeatures.heroLines`, display face, bold, `--checkin-dim`:
     on one line, or a sentence on each, never broken inside one); and, under
     them, small `Sign in with Bluesky, or any Atmosphere account.`
     (`--checkin-dim`).
   - A hidden heading (level 2) `A sample week`, then the first six tiles:
     Run and Mood wide (both columns; Run in the tile's row layout with its
     bars), Water, Stretch, Reading and Kitchen reno half width; a half tile
     shows no meta and its compact figure where the model has one. Each is
     the board's `Tile` (10) with the tracker's colour (`grey` when none),
     its name, the off-profile mark when not public, the figure and unit,
     the note or caption, and its chart (`MiniBars`, `Ring`, `DayBoxes`,
     `DayBoxes` of steps, `MiniLine`, `TrendLine`, `HBar`, `TileSession`,
     `TileQuote` by `kind`). Nothing on a tile opens; six of them take a
     press (§10.1a).
   - The challenge card across both columns: title `Autumn kilometres`
     (heading level 3), meta `Public challenge · 13 days left`, `Standings`
     labelled `Autumn kilometres standings`, then the line `4.4 km to 2nd.
     Tonight’s run counts.`
4. Under the board: the tag `Sample` and `Someone’s week, on a Sunday
   evening. Press a tile to try it: nothing is saved.` (web P7.6).
5. `What else it does` (§10.1b), then `How your data works` (h2): `Your
   account lives on a host you choose: Bluesky runs one, so do others, and you
   can run your own. Every tracker and every entry is a record in that
   account, readable by any app in the Atmosphere, and it moves with you if
   you change hosts.` + `DataLevelsView` (§10.2). The web has one more section
   after it, `Coming soon to iPhone and iPad` (`IosSoon.jsx`: what this app
   adds), which the app leaves out (00 §7, C-303).
6. **The legal links** (#168), quietly at the end of the page, above the
   foot: a container labelled `Legal` holding three text links, `Privacy
   policy` · `Terms of use` · `Contact` (the dots decorative, hidden from
   VoiceOver), caption size, semibold, `--dim`, wrapping. Each opens the
   Safari sheet (§10.3) over the landing; none pushes a screen.

iPad (regular): the header holds the brand and the quieter pair (`Create an
account` as a text button, `Sign in` outline, small); the headline cell
holds the way in too (`Create an account` on the `--checkin-chip` fill,
`Sign in` the white on-dark button) above the small line. The board is four
columns at 14 pt gaps, every row at least a large tile tall (164 pt): the
headline two by two at the top left with Run, Water, Stretch and Mood beside
it, Reading and Kitchen reno under it, the challenge card two by two beside
those (its line at the card's foot), then Weight and Garden log; tiles at the
large size with `metaShort` where given and `deskNote` over `note`. It fits
a 1280 by 800 window. The page sits at the 1120 pt measure on the canvas. Under
the board `What else it does` keeps its columns, and `How your data works` is in
two halves: its words, and `DataLevelsView` on a panel beside them (one under
the other at the accessibility text sizes).

Sign in and Create an account push `SignInView` / `CreateAccountView`
carrying `from`: the link a sign-in page sent the visitor here from (`What
is Ethogram?`, §11.1, or a public page's brand, §2.15; `returnPathFor` of
it, `/` with none), so OAuth still returns to that link.

### 10.1a The tiles take a press (web P7.6; 00, I-136 settled as (b), C-310)

Six of the sample week's tiles log when pressed: Run, Water, Stretch, Mood,
Reading and Kitchen reno. Weight and Garden log take none. The rules are
TrackerKit's `LandingPlayRules` (05 §2.32.3, the port of
`utils/landingPlay.js`): a press is an entry in the sample as the store
would write it, drawn again by the board's own tile model, so the figure,
the note, the chart and the challenge's standings all move as the app's
would. **Nothing is saved or sent**: the presses are `@State` of
`LandingView` (`LandingPlay`), no store, no outbox, no defaults; leaving
the app or signing in forgets them.

| Tile | A press | Its name (`LandingPress.label`) |
|---|---|---|
| Run | tonight's run, the dashed bar, on or off; the standings count it (`Now 2nd. 4.8 km to 1st.`) | `Run, 5.9 km logged today`, a toggle |
| Water | one more glass up to the day's goal, then back to where it was | `Water. Add 1`, then `Water. Back to 5 glasses` |
| Stretch | today's box, on or off | `Stretch done today`, a toggle |
| Mood | today's rating: the scale's top two, then none | `Mood. Rate today Good`, `Mood. Rate today Great`, `Mood. Clear today’s rating` |
| Reading | the clock, running when the landing opens (12 minutes in, `clockHeadStart`): Stop logs the session, Start runs it again | `Reading. Stop the clock`, `Reading. Start the clock` |
| Kitchen reno | the next step, until every step is done, then back | `Kitchen reno. Tick Splashback`, …, `Kitchen reno. Untick the last 4 steps` |

- **The view.** `LandingView` holds `play = LandingPlayRules.start(Date())`
  and draws the board inside a `TimelineView(.periodic)`, every second
  while the clock runs and every minute while it is stopped, from
  `LandingPlayRules.played(model, play, now: tick.date, …)`, which gives
  `[LandingPlayedTile]` (`tracker`, `model`, `press`, `clock`) and the
  challenge. A press calls `LandingPlayRules.pressed(model, play, key,
  now: Date(), …)`, which answers the new `play` and what to say. The clock
  reads the device's real clock, never the store's or `-now`'s (C-310): the
  sample itself stays at its Sunday evening.
- **The tile.** `LandingSampleTile(tile:, onPress:)` gives the board's
  `Tile` a `target: .perform`, so the **whole tile** is the control and
  lights whole while pressed (10 §9.9, `TilePlateStyle`); `linkLabel` is
  the press's name, `pressed` its on or off for Run and Stretch. Water
  draws a plus beside its ring (a 44 pt round of `Palette.surface`, the
  label's ink plus; a drawing, not a second button, since the tile is the
  button: C-310). Reading's note is the clock's line, `Running · 12:04`
  in tabular figures while it runs and `1h 18m today` stopped (the day's sessions), its figure
  the week's total with the running seconds in it.
- **Motion.** The change is set inside `withAnimation(Motion.step)`: the
  figure rolls (`.contentTransition(.numericText())`), the ring, the bars
  and the boxes move, the challenge's rows change places and its line
  crossfades. None under Reduce Motion (`Motion.step.unless(reduceMotion)`).
- **VoiceOver.** Each pressable tile is one button named as the table
  says, its value the tile's figures as 10 says. Run and Stretch carry
  `.isToggle` and, on, `.isSelected`. Reading's running note is read as
  `Running for 12 minutes 4 seconds` (`LandingClockLine.spoken`) and the
  tile carries `.updatesFrequently`. After a press, what changed is posted
  as an announcement (`said`: the tile's own sentence, the session a
  stopped clock logged, where a run leaves you in the challenge), where
  the web has a polite status (C-310).
- **Tests.** `LandingPlayTests` (the fixture `landing-play-london.json`:
  28 presses in order, the board after each) and
  `AuthScreensTests.testTheLandingsTilesTakeAPress` (a glass added,
  Stretch ticked, the clock stopped, and a second launch opening on the
  same week).

### 10.1b What else it does (`Features.jsx`, `utils/landingFeatures.js`; web P7.7, C-313)

`FeaturesView` over `LandingFeatures`, whose words and samples are the web's
(`Fixtures/landing-features.json`). Nothing in it is a control.

Three cards (heading level 3, a sentence, then a sample of three rows drawn as
the app draws a row, over hairlines):

| Card | Words | Sample |
|---|---|---|
| `Trackers that log themselves` | `Connect a tracker to another Atmosphere app and it counts what you do there, from Bluesky posts to any other app’s records in your account.` | `Posts`, `12 posts this week`; `New artists`, `87 of 100 artists`; `Writing`, `3 essays this month`. Each says what it counts from as the connection form names it: the app's name where it knows one, else the address of its records |
| `Challenges` | `Set a goal, invite friends, and everyone counts toward it with a tracker of their own.` | `Twelve books`, `7 of 12 books · 2nd of 5`; `Stretch every day`, `9-day streak · 1st of 4`; `Easy rides`, `3 rides this week · 4th of 9` |
| `Groups`, with the tag `Beta` | `A group keeps its name, members and roles in every app that supports Atmosphere Groups.` | `Saturday Long Run`, `24 members · Open to join` (`AtGroupJoinPolicy.open`'s words); `Rowan`, `Pace setter`; `Imani`, `Member` |

Then four shorter items, a word with its icon and a sentence
(`LandingNote.words`): `Check-ins`, `Books and films`, `Workouts and routes`,
`Agent access`.

On a phone the cards are one under another and the items are rows with a line
between. On iPad the cards stand on the board's four columns, the first across
two of them, their samples lined up at the foot, and the items are four columns under
them. VoiceOver reads each sample as `Sample: Three challenges`, and a row as
`Posts, 12 posts this week, from app.bsky.feed.post`.

### 10.2 `DataLevelsView` (the landing's)

Three rows, a line between them (`LandingWordList`): the word's icon on a quiet
tile (10's `RowIcon`, tone `quiet`), the word, its text, and under a private
space's the not-encrypted sentence, dimmer. On iPad they stand on a panel
beside the heading (§10.1):

| Icon | Word | Text |
|---|---|---|
| globe | `Public` | `On your profile and in friends’ feeds, like a Bluesky post. New trackers start here, except health ones, which ask you first.` |
| eye-slash | `Off your profile` | `Kept off feeds and your profile here. The record can still be looked up, like an unlisted link.` |
| lock | `A private space` | `Only the people in it can ask for it. Spaces are new, so you may not be able to make one yet.` + `SpaceCopy.notEncrypted` (`A space limits who can ask for the data. It isn’t encrypted: the server that hosts your account, and any app you sign in to, can still read it.`, D-8) |

The landing alone draws it now (first run dropped its disclosure, §9.3), so
the p618 questions settled this way: "New trackers start here" is the
new-account default (D-6, Public since D-35), true for whoever reads the
landing; and since a
signed-out page can't know whether the visitor's host serves spaces, the
space card always shows and says they may not be able to make one yet,
rather than asking `SpaceStore`.

### 10.3 The legal pages (`screens/legal/*`, `constants/legal.js`, #168)

The web: three pages, `/privacy` (`Privacy policy`), `/terms` (`Terms of
use`) and `/contact` (`Contact`), public signed out (`publicPageOf` →
`legal`, §2.15), linked from the landing's foot (§10.1) and Settings' About
section (13), and named in the OAuth client metadata as `policy_uri` and
`tos_uri` (03's `config.js#legalUris`). Their words are data in
`constants/legal.js` (`POLICY_DATE`, `December 17, 2026` at `7ad3c23`,
moved on by #174's App Store and Patreon words; the header asks for it to
move with every change to the words, `CONTACT_EMAIL`,
the paths, and `PRIVACY`, `TERMS`, `CONTACT` as blocks `h` / `p` / `ul` with
`{app}` for the app's name, `**bold**`, `[[words|/path]]` in-app links and
bare emails as mailto links), drawn by `LegalPage.jsx`: a sub-page header
with the title and, for the first two, `Effective {POLICY_DATE}`; Back to
Settings signed in, the public Back signed out (§2.15); the scene title
`{title} · Ethogram`; the blocks in a 680 pt prose column; a foot `nav`
labelled `Legal` linking the other two pages, joined by ` · `.

At `7ad3c23` the words also say what Books and films do (#176, P10,
D-31), verbatim (`{app}` the app's name):

- In the privacy policy's "What you save in your account" list, after
  "Your account host’s policy": `**Books and films:** a Books tracker
  saves the books you add as Bookhive records, and a Films tracker saves
  the films you log, your stars and reviews as Popfeed records, in your
  account, where those apps read them. They’re public whatever the
  tracker’s own setting, and deleting the tracker leaves them there:
  remove a book or a film in {app} or in those apps.`
- In its "Services we rely on" list, after "Bluesky posts":
  `**Bookhive and Wikidata:** when you look for a book or a film, the
  words you type go to Bookhive’s or Wikidata’s search, and a book’s cover
  is loaded from where Bookhive keeps it (such as Goodreads’ image
  servers), which means they can see your IP address when it does.`
- The terms' "Other services": `{app} works with services we don’t run,
  such as your account host, Bluesky, Bookhive and Popfeed. We aren’t
  responsible for them, and their own terms apply.`

#176 merged the same day as #174 and left `POLICY_DATE` at `December 17,
2026`. These are facts of the app on both platforms (14: Books and Films
write the same records from iOS), so the one web page holds for the app as
it stands.

**Proposed ruling for iOS (C-194): the app does not draw the legal
pages; it opens the web's in an in-app Safari sheet.** `openLegal(_ page:
LegalPage)` (`LegalPage` = `.privacy`, `.terms`, `.contact`) presents
`SafariSheet` (`App/SafariSheet.swift`: `SFSafariViewController` wrapped in
a `UIViewControllerRepresentable`, presented as a full-height sheet, Reader
off, the app's tint, dismissed by its own Done) on the URL:

| Page | URL | Source |
|---|---|---|
| Privacy policy | `AppConfig.privacyPolicyURL` | I-48: `{TRACKER_WEB_APP_URL}/privacy` once the page exists; the same URL App Store Connect is given (24 §9.2) |
| Terms of use | `AppConfig.termsURL` | I-48: Apple's standard EULA by default, until the owner names terms of their own (I-75) |
| Contact | `{AppConfig.webAppURL}/contact` | the web page: the contact email for questions and privacy requests, Report in the app for an account or a post, privacy requests answered within 30 days, and the company and its postal address; nothing in it is web-only, so it holds on iOS as it stands |

Why not port `legal.js` and draw it natively: the policy is one live
document, changed by the owner on the web with `POLICY_DATE` moved on, and a
copy in the binary would be out of date until the next App Store release;
and the web text is the web's (`your browser’s storage`, `your browser’s
push service`, `a session token for your browser`, `The browser also
lists the accounts you’ve signed in with on it`, all still so at
`7ad3c23`), which is
false on iOS (the app keeps its accounts list in its own defaults and its
tokens in the Keychain, 03 §2.2a). I-48 already puts the iOS facts (25's
Health opt-in, 24's App Store supporters) on that one web page, so the
policy the app links and the one App Store Connect links are the same page.
A sheet rather than the Safari app keeps the visitor in the app, and the web
page needs no session.

- Signed in or out, the sheet opens over whatever is showing; it is no
  route (no `AppRoute`, no stack push, no boot shape). Offline the page
  doesn't load and Safari says so; the app adds nothing.
- A received link to a legal path (only if the site's
  `apple-app-site-association` claims it, which it should not: C-195)
  opens the same sheet, `RouteParser.publicPageOf(path) == .legal` deciding,
  over the landing signed out or the current screen signed in.
- `privacyPolicyURL` is optional in `AppConfig` (03's `Net/AppConfig.swift`;
  24 adds `termsURL` and `privacyPolicyURL` from `TrackerTermsURL` and
  `TrackerPrivacyPolicyURL`; both fields, and `webAppURL`, are already in
  00 §4's `Net/AppConfig.swift` row): with none (a Debug
  build before the page exists), the landing and Settings leave the Privacy
  policy link out rather than open a blank sheet. A Release build fails
  without it (24 §9.2), so a shipped app always has it.
- Accessibility: each link is a `Link`-styled button with the link trait;
  the sheet is Safari's own.

**Owner question (I-74): how should iOS show the legal pages?**
(a) the web pages in an in-app Safari sheet (default; above); (b) a native
rendering of `legal.js` ported as TrackerKit data (the block types and the
inline rules above; works offline, but needs an App Store release for every
policy change and its own iOS-true text); (c) open them in the Safari app
(leaves the app). Either way, before submission the web policy must say
what the iOS app keeps and where (the HealthKit opt-in, local reminders
rather than push, the session in the Keychain, App Store purchases, and
the accounts this iPhone has signed in with: the policy's "Accounts on
this device" says "The browser also lists…", which on iOS is the app,
keeping the same public fields in its own storage, a token for each
account in the Keychain, until one is forgotten in Accounts), with
`POLICY_DATE` moved on (I-48).

**Owner question (I-75): which Terms of use does the iOS app link?**
The web has its own `/terms` (#168). (a) Apple's standard EULA (default,
I-48's terms half, `TRACKER_TERMS_URL`'s default), until the web's terms
covering the App Store are live; (b) `{webAppURL}/terms` once they are, set through `TRACKER_TERMS_URL`, with the App Store Connect
"License Agreement" set to match. `legal.js` covers it (S0.7): support `handled by Stripe, or by Apple’s App
Store in the iOS app`, cancelling `in your Apple Account’s subscription
settings`, and Apple's refunds under its own terms; that text is on main
at `7ad3c23` (#174, S0.7), so (b) is possible once it is live on the web,
and the default stays (a) until the owner sets `TRACKER_TERMS_URL`. The
privacy half of I-48 is not done yet: at `7ad3c23` the HealthKit opt-in,
local reminders and the Keychain are still missing from the web policy,
and its sign-in, storage, accounts and reminders paragraphs still speak of
the browser (`a session token for your browser`, `your browser’s
storage`, `The browser also lists the accounts…`, `Your browser’s push
service`).

---

## 11. Sign in and create an account (`screens/auth/*`)

`AuthFrame`: one centred column (max ~440 pt), the way back at the top, the
brand, `h1` title + lede, the content. The scene's title is the page's
title (`Sign in`, `Create an account`; the web's tab `{Title} · Ethogram`,
§2.3). On phone the words (the brand, the h1 and lede, the small notes and
the privacy line) sit at the 22 pt inset, as the landing's and first run's
do; fields, buttons and the alert boxes keep the 16 pt gutter (the p618
alignment fix, shipped).

Auth on iOS: 03's `AuthSession` (00 §5 renames this file's `AuthModel`)
drives the BFF OAuth with `ASWebAuthenticationSession` on the native
callback 03 §2.5 names (S0.5: an https callback on the app's associated
domain, the one to use, else the `app.ethogram://oauth/callback`
scheme; no URL type is registered, C-15), storing a BFF session token per
DID in the Keychain (03 §2.2a); `isReady`,
`isAuthenticated`, `session`, `authError`, `offline`, `needsSignIn`,
`signInReason` (`expired`, `reauth` or, with #166's granular scopes,
`scope`: §2.10) as in data-map §1.1; `hasWriteAccess(_:)` and
`requestAccess(_:)`, each taking a list of collection NSIDs (C-132;
another app's collections, asked for when needed), are 03's (03 §3.4),
called by 14's book and film sheets (14 §2.11), not this file's. The
screens below also read P9.1's accounts from it (web `useAuth`):
`accounts` (the list this device has signed in with, each with
`signedIn` and `active`),
`switchAccount(did, leavePending:, to:)`, `changesLeft()`,
`signOutAccount(did, discardClock:)`, `forgetAccount(did)` and
`checkAccounts()`; 03 names them in Swift (C-196). A cancelled web
session maps to `access_denied` → `Sign-in was cancelled. Try again when
you’re ready.` `hadSession` is a UserDefaults flag.

### 11.1 Sign in (`/sign-in`, or any deep link while signed out)

- Where it returns (`returnTo`): on a deep link (any signed-out address the
  gate shows the sign-in at), that address with its query
  (`returnPathFor(path + query)`: a group's page is `/friends/groups?group=…`);
  at `/sign-in` (pushed from the landing, a public page's bar or Create an
  account), the `from` that page passed (`returnPathFor(from)`, `/` with
  none).
- **Steps** (P9.1, D-29, anisota's pattern; `SignIn.jsx#TITLES`), each its
  own title: `accounts`, **Welcome back**, opened first when this device
  has signed in before (`auth.accounts` not empty); `handle`, **Sign in**;
  `found`, **Is this you?**. `AuthFrame`'s `step`: on a change the column
  scrolls to its top and VoiceOver focus moves to the title; the step
  slides (`stepTransition`, §2.18, none under Reduce Motion); a step
  change clears the error and the notice.
- Top: on a step with one before it (`found` → `handle`; `handle` →
  `accounts` when this device has accounts), `‹ Back` to that step (from
  `found` it cancels the lookup, as `Not you?` does); else at `/sign-in`,
  `‹ Back`; on a deep link, `What is Ethogram?` (a
  small text button with no chevron → the landing, carrying `from:
  returnTo`, so the landing's Sign in and Create an account still return to
  the link: the p618 fix, shipped).
- Title per step; the lede `Use your Bluesky account, or any Atmosphere
  account.` only on `handle`.
- Errors (alert icon, announced) above the step: the OAuth error words;
  offline `You’re offline. Signing in needs a connection.` (re-announced on
  each press); a notice (an alert) for a lookup that couldn't ask, or a
  Forget refused for a clock (below).
- **Welcome back** (`accounts`): `On this device` (h2) with `Edit` / `Done`
  (a toggle: `.isToggle`, `.isSelected` while editing), then each saved
  account newest first as an `AccountRow` (§11.3: avatar, name, `@handle ·
  here yesterday`). A press continues as it: one signed in here →
  `auth.switchAccount(did, to: returnTo)`, in process (§2.1), the row busy
  `Signing in`; one signed out, or a switch refused (`signed-out`,
  `reauth`) → `auth.login(signInIdOf(account), redirectPath: returnTo)`,
  the row busy `Opening {host}` (`openingWords`; the host is looked up in
  the background, 03's `resolveSignInHost(did)`, `Opening your host` until
  it lands). A refused switch that finds the device offline unlocks the
  row and shows the offline line (the web's `leave()` returns early there
  and leaves the row busy `Signing in`; that slip is not ported). While
  editing each row loses its chevron and its press, and
  `Forget` (a secondary sm button, accessibility `Forget {@handle} on this
  device`, `accountLabel`; the line beside it is the `@handle` alone; its second press for changes never sent or a
  deletion that isn’t finished: §11.3) takes it off this device: one still signed in
  here is signed out first (`auth.signOutAccount(did, discardClock:)`);
  when its snapshot holds a clock running only on this device the first
  press refuses with the notice `{@handle} has a clock running only on
  this device. Forget it again to discard the clock.`, and a second press
  on it within 60 s (`CLOCK_WINDOW_MS`) discards the clock. Forgetting the
  last account ends editing and goes on to `handle`. `Use another account`
  (secondary, disabled while editing) → `handle`.
- **HandleField**: label `Your handle`, placeholder `you.bsky.social`,
  `.textContentType(.username)`, no autocapitalisation or autocorrection,
  submit label `.go`; suggestions after 2 characters (220 ms debounce, a
  late answer to an older query dropped;
  `app.bsky.actor.searchActorsTypeahead?q=&limit=6`, an **unauthenticated
  GET to `typeahead.waow.tech`, then to the public Bluesky AppView** (03
  §2.8.5; never a PDS: nobody is signed in yet), no host answering → no
  suggestions) in a list `Suggested handles` under the field (avatar,
  display name, `@handle`); picking fills the handle and keeps focus, and no
  list shows for the picked words until the next keystroke.
  Announce `{n} suggestion(s). Use the arrow keys to pick one.` (400 ms
  after the results land) / `{handle} picked`. Hardware ↓/↑/Return/Esc
  navigate as the web combobox.
- Validation on submit, before anything else, on the typed words cleaned
  by `SignInIdentity.normalize` (`normalizeSignInInput`: invisible
  characters dropped, NFKC, trimmed; a `bsky.app/profile/…` link becomes
  its handle, decoded; then an `http(s)://` address passes as it is, and
  anything else, a link's handle too, has its leading `@`s dropped and is
  lower-cased) and sorted by `classify`
  (`classifySignInInput`: `empty`, `url`, `did`, `handle`): empty → `Type
  your handle, like alex.bsky.social.` (`AuthWords.noHandle`, the web's
  `NO_HANDLE`); else `handleProblem`: `A handle has no spaces. It looks like
  alex.bsky.social.`; `A handle is letters, numbers, dots and dashes, like
  alex.bsky.social.`; `Use your full handle, like alex.bsky.social.` (a DID
  or `https://` host passes). The words are the field's error (under it,
  and its accessibility hint), and focus moves to the field after they are
  set, so they are read with it; when the press came from the field itself
  (Return, focus already there), a hidden status says them instead (an
  announcement, keyed per press so the same words are said again). Typing
  clears them, and the notice.
- Offline: no redirect; the offline line again (above).
- `Continue` (primary; busy `Looking up your account` while it looks,
  `Taking you to your account` while a host's address or Continue anyway
  leaves) looks the account up before it leaves (`IdentityLookup`, §11.3;
  03 §2.2a): the public profile, its PDS and the authorization server that
  PDS names. A host's address (`url`) skips the lookup and leaves at once
  (`auth.login(value, redirectPath: returnTo)`). No such account → said
  as the field's error, like a validation problem: `No account has the
  handle @{h}. Check the spelling, or use your full handle, like
  alex.bsky.social.` (`notFoundWords`); a lookup that couldn't ask → the
  notice `Couldn’t look up @{h} just now.` (`lookupFailedWords`) with
  `Continue anyway` (a text button in the notice, busy while it leaves),
  straight to `auth.login(value, redirectPath: returnTo)` with what was
  typed.
- **Is this you?** (`found`; Back and `Not you?` return to the field, the
  lookup cancelled, the typed words kept): `AccountFace` (§11.3: the
  avatar at 60 pt, the name, the `@handle` when it differs from the name),
  then `Continue at {host}` (`continueWords`; an arrow after it; busy
  `Opening {host}`, `openingWords`; `Continue to your host` and `Opening
  your host` when no host was found; a `*.bsky.network` PDS reads
  `bsky.social`) → `auth.login(did, redirectPath: returnTo)`
  (`signInIdOf`: by the DID, since a saved handle can be stale), with `You
  sign in on {host}’s own page, then come straight back.` under it
  (`hostPageWords`; `your host` with none), and `Not you?` (a text button).
  An account still signed in on this device reads `Continue` (busy
  `Signing in`, no arrow, no line) and switches to it without leaving,
  `to: returnTo` (a refused switch leaves for its host as above). 03 keeps
  `returnTo` in the router across the web session (§2.15).
- The privacy line shows only on `handle`; `New to the Atmosphere?` and
  Create an account on every step but `found`.
- Signed in, the accounts on this device are the Accounts sheet's (§11.3),
  opened by `openAccounts()` from You's and Settings' `Accounts` row (13
  §11.2: `2 signed in` once more than one is signed in here,
  `accountsRowValue`). Spec §6 "Sign in and accounts" has the rest.
- `New to the Atmosphere?` + `Create an account` (secondary), pushing
  `CreateAccountView` with `from: returnTo`.
- Privacy line: `What you log is saved to your own account, where anyone can
  look it up. New trackers start Public, except health ones, which ask you
  first.`

Error words (`signInErrorWords`): `Sign-in was cancelled. Try again when
you’re ready.` · `That sign-in link has expired or was already used. Sign in
again.` · `Your account’s host isn’t answering right now. Try again in a
moment.` · `Sign-in isn’t set up on this copy of the app yet.` · `Couldn’t
sign you in. Try again.` · native only (C-137): `Your account’s host
can’t show its consent page, so the app can’t sign in to it this way.`

The mapping (first rule that matches the trimmed raw error; empty → no
words; nothing matches → the generic sentence). Port the regexes exactly,
case-insensitive except `VITE_BACKEND_URL`:

| Regex | Words |
|---|---|
| `access_denied\|denied\|reject\|cancel` (i) | cancelled |
| `expired\|already used\|unknown authorization session\|invalid_grant` (i) | expired |
| `temporarily_unavailable\|unavailable\|timed? ?out\|timeout\|ECONN\|fetch failed\|network` (i) | host not answering |
| `VITE_BACKEND_URL` (case-sensitive; natively: the BFF base URL is missing from Info.plist) | not set up |
| `NATIVE_CONSENT_UNSUPPORTED\|consent page` (i; native only, C-137: a scheme sign-in whose account's server lacks `prompt=consent`, 03 §2.5; `AuthSession.login` sets `authError` to the backend's sentence) | no consent page |

Verified vectors (node): `access_denied` → cancelled · `invalid_grant` →
expired · `fetch failed` → host not answering · `boom` → generic. The
native row: the backend's `This account's server can't be asked to show its
consent page, so the app can't sign in to it this way.` → no consent page
(the web's four rules give it the generic sentence; the row matches none of
the vectors above, nor `VITE_BACKEND_URL is not set.`).
`handleProblem` vectors: `alex bsky` → no spaces · `al_ex.bsky` → letters,
numbers, dots and dashes · `alex` → full handle · `@Alex.Bsky.Social`,
`did:plc:x`, `https://pds.x` → no problem. `cleanHandle` trims, drops one
leading `@` and lower-cases; since P9.1 only `handleProblem` calls it (the
submit cleans with `SignInIdentity.normalize`).

`SignInIdentity` vectors (check-shell at `2ac5180`, "auth · who a sign-in
handle names"): `normalize`: `@Alex.bsky.social ` → `alex.bsky.social` ·
a zero-width space and a right-to-left override around it → the same ·
`https://bsky.app/profile/alex.bsky.social/post/3k` → `alex.bsky.social` ·
`https://bsky.app/profile/did%3Aplc%3Aabc` → `did:plc:abc` ·
`https://pds.example.com` → itself · nil, `  ` → `''`. `classify`: `''`
empty · `https://x.test` url · `did:web:x.test` did · `alex.bsky.social`
handle. `hostLabelForPds`: `https://morel.us-east.host.bsky.network` →
`bsky.social` · `https://pds.example.com:8443/x` → `pds.example.com` ·
`nope` → nil. `hostFromResourceMeta`: the first `authorization_servers`
entry that is a URL, by hostname (`['junk', 'https://bsky.social']` →
`bsky.social`); none → nil. `identityFromProfile`: the public fields
(`displayName` trimmed); `handle.invalid` stands in as what was typed,
unless what was typed is the DID (then nil); no DID → no identity.
`signInIdOf`: the DID, else the handle, else nil. Words: `Continue at
bsky.social` / `Continue to your host`; `Opening bsky.social` / `Opening
your host`; `You sign in on bsky.social’s own page, then come straight
back.`; `No account has the handle @nope.test. Check the spelling, or use
your full handle, like alex.bsky.social.` (one leading `@` dropped from
what was typed, then `@` put back); `Couldn’t look up @a.test just now.`

`returnPathFor(path)` (`authWords.js`, P6.18/P6.19): `path` is a path with
its query, if any. Not a string, or not starting with a single `/` → `/`.
Else resolve it against a dummy origin (`URL(p, 'https://app.invalid')`;
in Swift `WebAddress`, never `URLComponents`: Foundation keeps a backslash, dot
segments and a host's capitals, so `/\evil.example/x` reads otherwise than in
a browser); a resolved path that doesn't start with a single `/`, or that is
`/sign-in` or `/create-account` (a trailing slash allowed) → `/`; else drop
the query items `ref`, `session`, `did`, `signin`, `error` (the trip's own)
and return the path and what is left of the query; the hash is dropped.
Vectors (node at HEAD): nil, `''`, `x`, `/`, `//evil.com/x`, `/sign-in`,
`/sign-in/`, `/create-account?x=1`, `/.//host`, `/a/../sign-in` → `/` ·
`/profile/mira.test` → itself · `/friends/groups?group=at%3A%2F%2Fx&ref=me`
→ `/friends/groups?group=at%3A%2F%2Fx` ·
`/profile/x?session=a&did=b&signin=c&error=d&keep=1` → `/profile/x?keep=1` ·
`/profile/x#hash` → `/profile/x` · `/%2e%2e/x` → `/x`. Check the Swift
resolver against these: the web's `URLSearchParams` re-serialises the query
it keeps (form encoding), so compare the kept items, not only the string.

### 11.2 Create an account (`/create-account`)

- `‹ Back`; title `Create an account`; lede `Your account lives on a host you
  pick, the server that keeps your handle and your data. You can move to
  another host later and keep everything.`
- List `Choose a host` (`PDSHosts`, `config/pdsHosts.js`; `host` is what
  `login` receives):

  | id | name | host | region |
  |---|---|---|---|
  | `bluesky` | `Bluesky` (`Recommended`) | `https://bsky.social` | `United States` |
  | `blacksky` | `Blacksky` | `https://blacksky.app` | `United States` |
  | `eurosky` | `Eurosky` | `https://eurosky.social` | `Germany` |
  | `selfhosted` | `self-hosted.social` | `https://selfhosted.social` (no hyphen) | `United States` |

  Accessibility `Create an account on {Bluesky}, {United States}{, {value
  lower-cased}}`, the value being what the row shows (`Recommended`, or
  `Redirecting` on the one pressed: `…, recommended` / `…, redirecting`);
  tapping one shows `Redirecting` as its value, marks it busy and locks the
  rest → `auth.login(host.host, redirectPath: from)` where `from` is
  `returnPathFor(start.from)` (the landing, the sign-in and a public page's
  bar pass it). The rows unlock if the session fails to start or is
  cancelled.
- Errors: when `signInErrorWords(message)` is the generic sentence, `Couldn’t
  reach that host. Try again, or pick another.`, else the mapped words;
  offline `You’re offline. Making an account needs a
  connection.` (re-announced on each press).
- `Sign in` at the foot always pushes `SignInView` at `/sign-in` carrying
  `from` (a public page draws itself at its address, not the sign-in, so
  the deep link itself is no longer the way there).
- `You choose a handle and a password on the host’s own page, then come back
  here signed in. The same account works in Bluesky and other Atmosphere
  apps.`
- `Already have an account?` + `Sign in`.

### 11.3 The Accounts sheet (`screens/accounts/*`, P9.1, D-29; `openAccounts`)

This file draws it (`Screens/Accounts/`, presented by `OverlayHost`, §2.8);
13 §11.2's `Accounts` row in You and Settings opens it with
`openAccounts()`. The sign-in's steps (§11.1) share its face, its row and
its lookup.

**`IdentityLookup`** (port of `useIdentityLookup.js`; `@MainActor
@Observable`, app target): one lookup at a time (a new one, `cancel()` or
the view going away drops the last), taking at least 450 ms
(`FINDING_MIN_MS`, anisota's), so a fast answer doesn't flash the spinner.
`lookup(_ value:) async -> IdentityLookupResult`: `.identity(SignInIdentity)`
(its `host` possibly nil), `.notFound`, `.failed` or `.aborted`. It calls
03's `IdentityService.resolveSignInIdentity` (03 §3.7, TrackerKit
`Services/IdentityService.swift`, the port of `services/identityService.js`:
the public AppView's `getProfile`, 8 s, else `resolveHandle`; a 4xx answer →
not found, any other failure → failed; then `resolveSignInHost`: the DID
document's PDS, its `/.well-known/oauth-protected-resource` (4 s) first
authorization server, else `hostLabelForPds`): `IdentityNotFound` →
`.notFound`, a cancelled task → `.aborted`, any other error → `.failed`.
The words and parsing are TrackerKit `SignInIdentity` (§16).

**`AccountFace`, `AccountRow`** (port of `AccountFace.jsx`): the face is an
`Avatar` at 60 pt (decorative), the name (`accountName`: the display name,
else the handle, else the DID) and, when it differs from the name, the
`@handle` (`accountHandle`). The row is a large `ListRow`: an `Avatar` at
40 pt, the name, the subtitle `accountMeta` (`@b.test · here yesterday`;
`lastHereWords`: `here today`, `here yesterday`, `here {3} days ago`,
`here a week ago`, `here {n} weeks ago`, `here a month ago`, `here {n}
months ago`, `here over a year ago`, nothing when unknown) unless given,
and as its value its busy words (marked busy, no chevron) or what it is
given.

**The sheet** (`SheetScaffold`, 10; detents §2.8). Three steps, each its
own title: `list` **Accounts**, `add` **Add an account**, `found` **Is this
you?**; it opens on `add` when the payload's `intent` is `.add`, else on
`list`. A step change clears the notice and the field's error and ends
editing; focus then goes to the field (`add`; the keyboard rule of 10
§8.1), the face (`found`) or `Add an account` (`list`). Notices (an alert
icon, announced) sit at the top of the body. On open: `auth.checkAccounts()`
(which saved sessions still stand; left to finish), and 03's
`IdentityService.loadAccountProfiles(dids)` (03 §3.7; the public AppView's
`getProfiles`, at most 25, never throws) for the signed-out accounts that
`AccountList.needsRefresh` (no face or no handle), the answer kept with
`refreshAccounts` (`lastUsed` and signed out kept); only that profile
load is cancelled with the sheet.

- **list**: a list labelled `Signed in here` (accessibility label only):
  the account you're in first (`.isSelected`, the web's `current`; its
  subtitle the `@handle` alone; a check as its value; no press), then the
  others signed in here, each pressed to switch; then, when there are any,
  the heading `Signed out` (h3) and their list, each pressed to sign back
  in at its host. Foot: `Edit` / `Done` (secondary, a toggle; shown only
  when there is another account; disabled while leaving) and `Add an
  account` (primary, full; disabled while editing or leaving). Busy words
  on a row: `Switching`, or `Opening {host}` (`openingWords`).
- **Editing**: each other row's subtitle is its `@handle` alone, its press
  and chevron go, and a secondary sm button takes its trailing place: `Sign out`
  (accessibility `Sign out of {@handle}`) on one signed in here →
  `auth.signOutAccount(did, discardClock:)` (its snapshot, check-in device
  settings and spaces cache go, its queued writes stay; 02, 03 §2.2a; the
  rows of 02's account-change hub run with `.forgotten`, 02 §3.10, so its
  Apple Health links on this iPhone are forgotten too, with no question,
  25 I-107's default (a)): when
  its snapshot holds a clock running only on this device the first press
  refuses with the notice `{@handle} has a clock running only on this
  device. Sign out again to discard it.`, and a second press on it within
  60 s discards the clock; `Forget` (accessibility `Forget {@handle} on
  this device`) on a signed-out one → `auth.forgetAccount(did, losing:)`,
  which since 26 December 2026 takes everything it left here, its queued
  changes too. With changes never sent, or a deletion that isn’t finished,
  the first press only says so (`AccountDeletionWords`) and a second one
  within 60 s goes on; a second press counts only once its words were up for
  0.6 s (`AskedAgain`; `CLOCK_WINDOW_MS` is its 60 s), so a double tap
  answers nothing. Nor does any press on Sign out or Forget in the 0.6 s after
  either took a row away, since the next account's row comes up under the finger
  (one instant for both, the web's `screens/accounts/rowMoved.js`). An account
  whose deletion has begun here reads `Deleting
  isn’t finished` in its row. Editing ends once a Forget leaves nothing else to
  edit. The account you're in
  signs out from Settings' Sign out (13 §12.10), never here.
- **A switch** (an account signed in here, from the list or `found`):
  leave the account you're in (below) with the title `Switch to
  {@handle}?` and the confirm `Switch`, then `auth.switchAccount(did,
  leavePending: true)`: done (`offline` too: it moved without an answer) →
  the account change of §2.1 (every overlay closes, this sheet with them,
  and the app lands on Home); refused while offline → the notice `You’re
  offline. Signing in needs a connection.`; refused otherwise
  (`signed-out`, `reauth`) → straight to its host,
  `auth.login(signInIdOf(account), redirectPath: "/")`, with no second
  ask and no host lookup (the web's `doSwitch`): the row's busy words
  become `Opening your host`, and `found`'s button keeps `Switching`.
- **Signing back in** (a signed-out account): offline → the same notice;
  else its host is looked up in the background (`resolveSignInHost`) for
  the row's busy words, and it leaves the account you're in with the title
  `Sign in as {@handle}?` and the confirm `Continue`, then goes to its host:
  `auth.login(signInIdOf(account), redirectPath: "/")`. A trip that comes
  back signed in adds the account and makes it the one you're in (the
  account change of §2.1); one that fails or is cancelled unlocks the rows
  and says `signInErrorWords` in the notice (the web's `toHost` catch;
  natively the session's completion stands for the web's back/forward
  restore, `useRestored`).
- **Leaving the account you're in** (`leaveCurrent`): first the
  unsaved-changes ask of §2.1 (I-79); then the row or button is
  busy while `auth.changesLeft()` sends what it queued (at most 4 s,
  `SWITCH_FLUSH_MS`) and counts what is left; none → on; some → the sheet
  hands off to a `ConfirmSheet` (13 §1.4, C-39): the title above, the
  message `switchPendingWords(n, current, unkept:)` (`One change hasn’t synced yet.
  It stays on this device and syncs when you’re back as @a.test.` / `3
  changes haven’t synced yet. They stay on this device and sync when you’re
  back as @a.test.`: the account being left, `this account` without one),
  `Stay` (keep; focus starts there) and the confirm; Stay hands back to the
  sheet. The changes stay in the outbox keyed to that DID and drain when it
  is back (03 §2.2a). Those this device's storage wouldn't take don't, and the
  message says so: `This device can’t keep it, and coming back as @a.test
  won’t bring it back.` (03 §5.2a has the rows).
- **add**: `HandleField` (§11.1) in a form; foot `Back` (secondary; cancels
  a lookup and returns to `list`; disabled while leaving) and `Continue`
  (primary, full; busy `Looking up the account` while it looks, `Taking
  you to the account` while it leaves). The submit is §11.1's: `normalize`,
  `classify`, empty → `Type your handle, like alex.bsky.social.`, else
  `handleProblem`, said under the field with focus moved there (already
  there: the words are set, no hidden status here); offline → the notice;
  a host's address → leave the account you're in with the title `Add an
  account?` and the confirm `Continue`, then `auth.login(value,
  redirectPath: "/")`; found → `found`; not found → `notFoundWords` under
  the field; a lookup that couldn't ask → the notice `lookupFailedWords`
  with `Continue anyway` (busy while it leaves), which leaves as a host's
  address does, with what was typed.
- **found**: the face as one element (`.accessibilityElement(children:
  .combine)`, label `Is this you? {@handle}`), where focus lands. The
  account you're in → `You’re signed in as {@handle} now.` and the foot
  `Back` (secondary, full) to `add`, no `Not you?`. One signed in here →
  the foot `Switch to {@handle}` (primary, full, no arrow, busy
  `Switching`), as a switch above. Any other → the line `hostPageWords(host)`
  and the foot `continueWords(host)` (primary, full, an arrow after it,
  busy `openingWords(host)`): offline → the notice; else leave the account
  you're in with the title `Sign in as {@handle}?` and the confirm
  `continueWords(host)`, then `auth.login(signInIdOf(identity),
  redirectPath: "/")`. Both of the last two end with `Not you?` (a text
  button to `add`, disabled while leaving).
- Close (the scaffold's `Close` and a swipe down) is disabled while a
  switch runs; closing cancels a lookup.
- Signed out the sheet never opens (`.accounts` needs an account, §2.8):
  Welcome back (§11.1) is the signed-out list.

---

## 12. Not found (`screens/notfound`)

Pushed for an unknown deep link: title `Page not found`; `Empty` `Nothing
lives at this address` / `The link may be old, or the page may have moved.`
+ `Go to Home` (small) → Home tab root.

## 13. Shared: `TrackerGlyph` (`screens/shared/TrackerGlyph.jsx`)

`TrackerGlyphView(tracker:, kind:, emoji:, size: 20)`
(`Screens/Shared/TrackerGlyphView.swift`): **the tracker's emoji** (web
D-37), `TrackerGlyph.emoji(for:kind:)` (05 2.7.5: its own, else a word in
its name, its sport, how it is logged, its substrate; never empty), drawn
through 10 §7.1's `LeadMarkView` at 1.1 times `size`. Always decorative
(`.accessibilityHidden(true)`); the row beside it carries the name. Used in
every row, card and sheet in this slice: wherever this spec says a
tracker's glyph or `TrackerGlyph(name:)`, it is this emoji (00 C-285), on
the tracker's tint in a row or a tile and on white on a solid. Until D-37
it was the DesignSystem line icon named by `glyphNameFor`.

---

## 14. Native additions in this slice (summary)

| Addition | Where | Notes |
|---|---|---|
| `fullScreenCover` flows, native tab bar and split view | shell | §2.3, §2.5 |
| `.refreshable` | Home, Check-ins | NET |
| Running clock in `.tabViewBottomAccessory` + Live Activity with `StopClockIntent` | §2.7 | ActivityKit |
| Local-notification reminders with Start/Later actions | §7.4 | replaces web push; owner to confirm |
| `NextCheckinWidget`, Control Center "Start check-in" control | §3.9 | App Group snapshot |
| `StartCheckinIntent` (Siri: "Start my evening check-in"), `LogTrackerIntent` handing off to the log sheet, `OpenHomeIntent` | App Intents file | intents route through `AppRouter` |
| Foundation Models: suggest a check-in question; shape a typed first-run idea | §7.1, §9.1 | only when available; never auto-writes |
| HealthKit hooks | first run, check-in and log sheet | first run's conditional `health` step and its `joinSentence` words (§9, §9.3; 25 §3.1); a Health-linked tracker that fills itself in reads like a connected one (C-8's `logsItself`: never asked, a hand log refused); a workout tracker linked to Health is still asked and answered only by stored rows (C-214), and Same again starts from the stored row (C-231); no `From Health` pick on an amount card (C-95: it would publish a Health figure as a hand entry); owned by 20 and 25 |
| Haptics | one-tap writes, celebration | `sensoryFeedback`, respects `preferences.haptics` |
| `PhotosPicker` | journal, profile picture | |
| `SFSafariViewController` sheet for the legal pages | landing foot, Settings' About (13) | §10.3, C-194; no native rendering of `legal.js` |

---

## 15. The p618 findings (retired `docs/design/p618-findings.md`): all shipped on the web

PR #158 (P6.18) fixed every finding this list carried; the findings file is
retired. The port follows the shipped behaviour, specified where it now
lives:

1. Home rail gap line: `HomeModel.rankLine` over `Groups.gapWords` (§3.8).
2. Log sheet focus after picking a tracker (§8.1).
3. Check-in focus: one screen for every phase, focus kept on arrival; `lost`
   puts it on Try again (§4.2).
4. `remindsHere` with `remindersLive` (§3.1, §7.4).
5. Summary race row through `useJoinedChallenge` (§5).
6. A failed first load: the check-in's `unloaded`, the summary's and the log
   picker's cards with Try again (§4.2, §5, §8.1, §2.16).
7. Home's offline "haven't loaded" only for an account never read
   (`loadedBefore`, §3.3).
8. Challenge rail: loading, offline words, failed with Try again, re-read on
   reconnect (§3.8).
9. Log picker's empty reasons and `See archived trackers` (§8.1).
10. Check-ins list leaves ordering with one row (§6).
11. Friends card and strip: the failed read (§3.6).
12. Log form's repeat names the row it fills (§8.2).
13. The let-go toast's `check-in` kept whole with a word joiner (§3.4).
14. Sidebar text and Home's hero agree within the hour (`dueSoon`, §2.3).
15. Ledger row targets: the web keeps 37 px (owner); the port keeps 44 pt on
    iPad, an open question (§3.7).
16. First run: the sync words in the top row (§9); the data-levels
    disclosure dropped, `DataLevelsView` the landing's (§9.3, §10.2); the
    profile vocabulary settled on Edit profile's side (§9.2).
17. Sign in: the deep link kept through `What is Ethogram?` (§11.1).

---

## 16. Logic that belongs in TrackerKit (pure, unit-testable)

Ports of the pure modules this slice calls; each takes `now`/locale as
arguments, no UI, no store access (the store passes its slices). Mirror the
web's check scripts as XCTest/Swift Testing suites (`check-home`,
`check-checkin`, `check-checkin-flow`, `check-checkin-setup`,
`check-reminders`, `check-welcome`, `check-shell`, `check-sharing`).
Phase 8 adds no TrackerKit module of this file's own: the units, private
fields, areas and workouts logic these screens call is 07's, 08's and 09's,
and 04's and 05's files grew the branches (cited by spec and JS name in the
sections above). This file's rows below gain only the shell's routing,
overlay, toast and legal-link pieces.

| TrackerKit type | Ports | Used by |
|---|---|---|
| `GatePhase` (`of`, `awaitingFirstLoad`, `signedOutView`, `bootChrome`, `flowBootShape`, `bootShape(path:)`; `SignedOutView`, `BootChrome`, `FlowBootShape`, `BootShape`; not `drawnPhase`, #172, §2.1), `Onboarding.needsOnboarding/looksFirstRun` | `app/gate.js`, `app/BootScreen.jsx#shapeOf`, `utils/onboarding.js` | AppRootView, BootView |
| `SyncWords` (`text`, `connection`, `shown`) | `app/syncWords.js` (`UPDATING_WORDS` not ported) | SyncStatusView |
| `Paths` (+ `groupPagePath`, `AREAS_PATH`; `areaPath` is 08's), `RouteParser` (`recordTarget` with `.area` for a plain public folder, `tabForPath`, `isMe`, `Me`, `recordKind`, `flowOf`, `publicPageOf` with `LEGAL_PAGES`, `PublicPage` with `.legal`, legacy redirects), `PageTransition` (`kind`, `sameScreen`), `Permalinks` (06) | `app/nav.js`, `app/pageTransition.js`, `utils/permalinks.js` | AppRouter, deep links, share links, the signed-out gate |
| `LegalPage` in `Util/Routing/Paths.swift` (`.privacy`, `.terms`, `.contact`; `path` `/privacy` `/terms` `/contact`, `title` `Privacy policy` `Terms of use` `Contact`, `of(path:)` with `publicPageOf`'s rule, `url(_ config: AppConfig) -> URL?` per §10.3's table, nil for privacy without `privacyPolicyURL` and for contact without `webAppURL`) | `constants/legal.js` (paths, titles; the text is not ported), `screens/legal/LegalPage.jsx#LEGAL_PAGES` | landing, Settings' About (13), deep links |
| `OverlayQueue` (`holdsCompose`, open/held/release; kinds `.compose`, `.log`, `.report`, `.import`, `.accounts`, `.library` (P10: payload `trackerUri`, `uri`, `film`); `needsAccount` = all six, `OVERLAY_NEEDS_ACCOUNT`; no `findOverlay`, no busy claim, C-186) | `app/overlays.js` | OverlayCenter |
| `ToastCenter` (02; `leaving`, `leaveDuration` 160 ms, `isShowing` false once leaving, `dismiss` once), `CelebrationCenter` (hold counter, pending) | `state/toastStore.js`, `state/celebrationStore.js` | everywhere |
| `StateToastRule` | `effects/useStateToast.js` | prompts |
| `Completions` (`snapshot(…, now:, partsState:, prev:)` with P9.2's `checkpoints` and `goals`, `events` with the `.checkpoint` kind, `title` with `{name} reached` and `Checkpoint reached`, `goalSignature`; 04 §2.18.3), `LevelClaim` (adopt/raise rule) | `utils/completions.js`, `effects/GoalWatcher.jsx` (`completionUndone`: the app's `GoalWatcher`, §2.11), `effects/LevelWatcher.jsx` | effects |
| `KeyboardRules` (`isCharacterKey`, gating) | `app/keyboard.js` | ShortcutLayer |
| `Theme` (`resolve`, choices) | `app/theme.js` | ThemeController |
| `HomeModel` (`homeCheckins` with `remindersLive`, `describe`, `dueSoon`, `soFarToday`, `todayTrackers`, `steadySplit`, `rowReading`, `trackerSubtitle`, `newWeekReadings`, `weekLedger`, `weekFigure`, `visibilitySentence`, `spaceSentence`, `friendsToday`, `friendsQuiet` with `failed`, `FRIENDS_FAILED`, `friendsCountText`, `pickChallenge`, `rankLine` over `Groups.gapWords`, `daysFmt`, `whenAsked`, `greetingFor`, `dateLine`, `partOfDay`, `timeWords`, `streakText`, `randomStretch`, `remindsHere(_:_:live:)`, `listWords`, `lastFinishedRkey`; `dayWords(…, partsState:)`; `partsState` into `soFarToday`, `newWeekReadings`, `weekLedger`; a workout's branches over 05's `trackerPage.js#workoutRowWords`, `workoutWeek` and 08's `broadcastFields`; `trackerSubtitle`'s pace over 05's `paceClause` (P9.2) and `rowReading`'s library year over 14's `Library.libraryRowWords` (P10); `pickChallenge` called with 06's `Groups.phaseOf`) | `utils/homeModel.js`, `utils/homeLetGo.js` | Home, sidebar |
| `NextCheckin.summary` (asks `HomeModel.dueSoon`) | `hooks/useNextCheckin.js#nextCheckinSummary` | sidebar, widget, Siri |
| `OneTap.action(for:entries:running:now:cal:)` (00's name; 05 §2.17; with P10's `.library` kind for Books, `Add`, and Films, `Log`) | `utils/oneTap.js` | Home, Trackers |
| `ClockWords` (`elapsedSeconds`, `formatElapsed` (`m:ss`, `h:mm:ss` from an hour; floors, negatives → 0; lives in `ui/ClockFace.jsx`), `formatDuration` (`42m`), `formatDurationPadded` (`1h 06m`, `42m`, `1h`, `0m` for 0, `42s` under a minute; verified with node)) | `utils/clock.js`, `utils/duration.js`, `ui/ClockFace.jsx` | clock strip, cards (`useArmedClock` is unused on the web: no port) |
| `CheckinModel` (occurrences, states, queue, progress, streak, catch-up, rank, slot progress, start target, seeded random) | `utils/checkin.js` | all check-in UI, reminders |
| `CheckinFlow` words and decisions (`cardKindFor`, `questionFor`, `noLabelFor`, `hintFor`, `keysLine`, `footHintFor`, `dayWord`, `sameAsTitle`, `queueTitle`, `occurrenceEntries`, `clockOnCard`, `sessionTimesFor`, `amountPicks`, `countPicks`, `amountStart`, `cardMeta` (with `partsState:` and P9.2's pace), `weekSeries`, `ratingWeekNote`, `lastNoteBefore`, `noteTitle`, `answerReading` (with `pace`, `now`, `partsState`), `sequenceFor`, `resolveOccurrence`, `summaryOccurrence`, `summaryLine`, `streakWords`, `privacySentence`, `laterWords`, `raceRank`, `raceTitle`, `challengePeriodWords`, `rowChanges`, `sessionRows`, `rowDetail`, `lastSessionBefore`; new at `ddecb23`: `isLiftForm`, `importedRowsOn`, `amountSeed`, the measured and workout branches; 04 owns them) | `utils/checkinFlow.js`, `utils/checkinFlowMerge.js` | check-in, summary |
| `CheckinFlowEngine` (the state machine of `useCheckinFlow`: phases, sequence/head/current, answer/skip/later/undo/back/next/show, undo plans, linking (an imported workout too, §4.7), finishing; the measured write and `lockedOnce` on new rows) with an effects protocol the app implements against the store (which gains `privatePartSpace()` and the `checkinRecords` read for linking) | `hooks/useCheckinFlow.js` | CheckinSession |
| `CheckinSetupDraft` (`draftFrom`, `scheduleFromDraft`, `deviceFromDraft`, `validateDraft`, `isDirty`, `promptChanges`, `addTimeSlot`, `removeTimeSlot`, `timesNote`, `trackerChoices`, `orderRows`, `toggleIn`, `moveIn`, `movedWords`, `scheduleWords`, `checkinRow`, `pauseState`, `untilWords`, `suggestName`, `suggestTime`, `SETUP_KINDS`, `PRIVACY_LINE`, limits) | `utils/checkinSetup.js`, `hooks/useCheckinSetup.js` (status logic) | Checkins, setup |
| `CheckinDevice` (times, window, remind per check-in; Later; Let go; keyboard shortcuts; keyed by DID in UserDefaults) | `state/checkinDevice.js` | everywhere |
| `ReminderRow`, `ReminderEligibility`; `LocalReminderPlanner` is 03's (03 §2.9, C-12: one-shot moments over 7 days, identifiers, pause handling, the earliest 60 kept) | `utils/reminders.js` (+ native) | setup, `ReminderCenter` |
| `TrackerPageLog` (`logKindOf`, `refusalFor`, `loggableTrackers`, `logDateFor`, `dayChoiceFor`, `amountPlan` with its measured plan, `numberWrite`, `presetWrite`, `logLabel(…, tracker:)`, `sheetHeading` (its private `titleFor`), `privacyFor` with column visibility, `columnPrivacyNote`, `longDay`; 05) | `utils/trackerPageLog.js` | log sheet |
| `Journal` (limits, `composerBlocker`, `choiceOptions`, `photoLabel`, `imagesForEdit`, `savedWords`, `SPACE_PHOTOS`), `TimeEntry` (`parseMin`, `fmtMin`, `seedFor`, `spanMinutes`, `crossesMidnight`, `timeLocked`, `sessionTimes`, `categoryOptions`), `ImagePrep` | `utils/journal.js`, `utils/timeEntry.js`, `utils/images.js` | log sheet |
| `FirstRun` (`planCheckins`, `joinSentence`, `seedItemsFor`, `areaWrites` (05), `checkinWrites`, `firstCheckin`, `plannedCounts`, `startTimes`, `deviceTimesWrite`, `alreadyTracking`, `startVisibility`, `pickedWords`), `FirstRunIdeas` (`IDEAS`, `ideaGroups`, `customIdea`, `findIdea`, `ideaIndex`), `FirstRunProfile` (`probe` result type, `profileWrite`, `inviterName`); the areas' `firstRunAreas` and `firstRunAreasLine` are 08's `Areas` | `utils/firstRun*.js`, `utils/areas.js` | first run |
| `LandingSample`, `LandingModel` (`model(now:cal:) -> LandingScreen { moment, sample, tiles, challenge }`, `LANDING_TILES`, `LANDING_CHALLENGE`; 05) | `utils/landingSample.js`, `utils/landingModel.js` | landing |
| `AuthWords` (`signInErrorWords`, `returnPathFor` with its query rules, `cleanHandle`, `handleProblem`, `noHandle`), `PDSHosts` | `screens/auth/authWords.js`, `config/pdsHosts.js` | auth, `PublicBar`, first run |
| `SignInIdentity` (P9.1: `normalize`, `classify`, `hostnameOf`, `hostLabelForPds`, `hostFromResourceMeta`, `identityFromProfile`, `identityHandle`, `identityName`, `signInIdOf`; the words `continueWords`, `openingWords`, `hostPageWords`, `notFoundWords`, `lookupFailedWords`; `IdentityNotFound` and `IdentityLookupFailed` errors; the value `SignInIdentity` itself, `{ did, handle?, displayName?, avatar?, host? }`), `Util/Auth/SignInIdentity.swift` | `utils/signInIdentity.js` | the sign-in, the Accounts sheet, 03's `IdentityService` (03 §3.7) |
| The accounts list and its words (P9.1: `sortAccounts`, `rememberAccount`, `markSignedOut`, `forgetAccountEntry`, `refreshAccounts`, `needsRefresh`, `partitionAccounts`, `nextAccountAfter`, twelve kept; `accountName`, `accountHandle`, `accountLabel`, `lastHereWords`, `accountMeta`, `accountsRowValue`, `switchPendingWords`, `carryOnWords`): 03's `enum AccountList` with `AccountEntry` and `DeviceAccount`, `Util/Auth/AccountList.swift` (03 §3.4; its `AuthSession` keeps the list), C-196 | `utils/accounts.js` | `AuthSession`, the sign-in, the Accounts sheet, 13's Accounts row and Sign out |
| `ShareCompose` (`isComposable`, `namesSpace`, `draftBudget`, `budgetWords`, `mentionWords`, `overWords`, `composeBlocker`, `blockerAnnouncement`, `offProfileName`, `composerPrivacy`, `firstRunLine`, `notNowWords`, `copiedWords`, `draftChanged`, `bskyPostUrl`), `RichText.postBudget` | `utils/shareCompose.js`, `utils/richtext.js` | composer |
| `TrackerGlyph.name(for:kind:)`, `TrackerLabels.colorIdOf(_:)` (04, built K1.4) | `utils/trackerGlyph.js`, `utils/labels.js` | every row |

View models in the app target stay thin: they observe the store, call these
functions with `now`, and perform effects (store actions, navigation, toasts,
haptics, notifications).

---

## Verification log

Adversarial pass against the source (`src/app/**`, `src/screens/{home,checkin,checkins,log,onboarding,landing,auth,notfound,shared}/**`, the hooks and utils they call, the tokens in `src/ui/tokens.css`, artboard D1 viewed). Test vectors were re-run against the real JS with node (React and React Router stubbed by a resolve hook in the scratchpad; nothing written to the repo).

### What was checked (about 330 claims)

| Category | Count | How |
|---|---|---|
| Constants, sizes, limits, tokens (radii, widths, durations, `SOON_MINUTES` 60, `EVENING_FROM` 17:00, `CATCH_UP_UNTIL` 12:00, `LOAD_WAIT_MS` 8000, `MAX_CHECKINS` 32, `MAX_TIMES`/`MAX_COUNT` 24, `PROMPT_MAX` 120, `NAME_MAX` 64, `DISPLAY_NAME_MAX` 64, `BIO_MAX` 256, toast ttl 3500, compose queue 5, image 4 / 2048 px / 950 000 B, typeahead 220 ms / 6 / 2, ledger 620/132/118 and 572/112/100 at 680, column 680/560, check-in 240/640, Progress 5/6, undo strip 48/44, page colours) | 48 | read |
| Algorithms and test vectors (sync words, duration words, `tabForPath` ×15, `recordTarget` ×8, path builders, `holdsCompose` ×4, composer privacy/mentions/budget/first-run/bsky URL ×9, `signInErrorWords` ×5, `handleProblem`/`cleanHandle` ×6, `returnPathFor` ×3, `homeModel` (`rowReading`, `trackerSubtitle`, `timeWords`, `randomStretch`, `friendsQuiet`, `visibilitySentence`, `rankLine`, `spaceSentence`, `greetingFor`, `dateLine`), `checkinFlow` (`questionFor`, `noLabelFor`, `ratingOptions`, `keysLine`, `summaryLine`, `queueTitle`, `dayWord`, `sameAsTitle`, `sessionTimesFor`), first-run `IDEAS`/`customIdea`) | 92 | node |
| Verbatim user-visible strings (empty states, toasts, hints, labels, a11y labels, errors, privacy sentences) | 150 | read, byte-compared incl. curly apostrophes |
| Store-action side effects and error paths (check-in answer/skip/later/undo/link/finish, log-sheet writes, setup save/delete, first-run finish/skip, composer post/dismiss, clock stop/start) | 24 | read |
| Navigation, gate and routing | 16 | read + node |
| Cross-spec names | 15 | grep of `docs/ios/port/*.md` |

### Corrections made (old → new)

1. §2.4 tab-root kicker `13/18, --dim` → `--fs-secondary` 14/20 semibold `--dim`; title `40–44 pt iPad` → 42/48 (`--fs-title-xl`), phone 34/40.
2. §2.5 `--checkin-page` "the one raised grey in dark theme" → #131218 in dark, the same as dark `--page` (only panels, chips, strip are raised).
3. §2.3 sidebar next check-in "dark button … and a white Start" → light: dark `--checkin` with Start as plain white words; dark: `--checkin-chip` with the white `--checkin-on` Start; name hidden from VoiceOver; not while booting.
4. §2.8 `composeHandler` "registered with the store (`TrackerStore.setBskyComposeHandler`)" → the composer registry (web `uiStore`, 02-store `ComposeRequests.setHandler`) that drains its queue (cap 5); added `openLogSheet` web-signature note (rkey/edit come via `openOverlay`), `openReport` target shape, `holdsCompose` path rule, `ov{n}` ids, unknown kinds close themselves; "presents the topmost" now says the web stacks all open overlays.
5. §2.9 `markTrackerShared` "(first-run only)" → whenever the payload has a `trackerUri` (the hook calls it on any successful post naming a tracker).
6. §2.9 composer privacy sentence order made explicit (`omittedAll` → more than three omitted → one to three → off profile (`This tracker` when unnamed) → one mention → several → anyone); link-card image is `ogImageUrl`, host from `link` else `embed.external.uri`; `mentionName`/`shortDid` rule and reseed key added.
7. §2.10 toast radius `18–20 pt` → 16 pt (`--r-field`); error ring is 1.5 pt `--ink` replacing the `--line` ring; "priority `.high` for errors" → the web region is polite for every type (native high priority marked as an addition); the action dismisses even when it throws.
8. §2.7 running clock "on every screen" → every shell screen; hidden only on the tracker's plain page path (history/edit still show it); never in flows or while booting. Added `stopClockWithToast` fallback name `the other tracker`, nil when no clock, and `startClockWithToast` (category rule, 3.5 s two-clock toast).
9. §2.11 Celebration haptic: recorded the web pattern `[12,30,12,30,24]` (`celebrate`), handled once per id. SignInPrompt type info and unknown-reason fallback; LoadErrorPrompt swallows refresh errors.
10. §3.2 Home bell: added target `/notifications`, dot badge, label `Notifications, {n} new` / `Notifications`; `Log` opens the picker. iPad: stated that it draws neither `So far today` nor `A new week`, today's card only when non-empty, rail drawn while loading.
11. §3.4 Let it go (Later case) "clears this device's Later list" → removes only the leftover's trackers (`setLater … false`, `clearLater` when nothing else remains), undo restores the whole earlier list; unfinished case key `{id}|{date}|{n}`.
12. §3.4 hero type sizes: phone 48/50 but 40/44 for `catchup`/`upcoming`; iPad `60–64 pt` → 60/62, 48/50 for `catchup`/`upcoming`/`waiting`; chips 32 pt (36 on iPad), Start 60 pt.
13. §3.5 TodayTrackers "On iPad … (heading level 3)" → the web leaves `headingLevel` at 2 inside the card (level 3 allowed as a native improvement); empty sections not drawn.
14. §3.5 `rowReading` `Last {…} on {Mon}` → `on {Mon 12}` (`dayName` = short weekday + day; verified `Last 71.4 kg on Mon 12`); added the ` · auto` strip and the zero rule; "no target" → "no reach target".
15. §3.5 LastNight "finished after 17:00" → before noon only, yesterday's newest by `finishedAt`, finished **at or after** 17:00, check-in still exists.
16. §3.7 ledger caption: `, grouped by check-in` only with more than one group or any check-in; `Not in a check-in` titled only after a check-in group; `order` tail is the remaining config order.
17. §4.2 loading phase also covers `ready` with no current card; `Opening …` lowercases the whole name.
18. §4.4 `questionFor`/`noLabelFor` "{name lowercased}" → `lower()`: only the first letter, only for `^[A-Z][a-z]` names (BJJ, iPad, 5k run stay); prompt `today` replacement rule (capitalised `Today` → `Yesterday` / `On Thursday`); workout test is a `sets`/`reps` field key; skipped hint lowercases the whole no.
19. §4.5 rating "default `Awful`, `Low`, `Okay`, `Good`, `Great`" → the check-in passes `ratingOptions(t)`, whose missing words fall back to the number (verified `1,2,3,4,5`), min/max truncation and `max <= min → min + 4`, ≤10 options.
20. §4.5 time amount mode: starts at 30 min (or the logged total), category start order, 0 writes nothing; picks verified `15m`, `30m`, `1h`.
21. §4.6 strip "Add a note … not a note card" → only after an answer (not a no or Later) of rating/amount/count/yes-no/workout/time/choice; card's own Add a note only for `takesNote` kinds and not on a card said no to; strip words per action listed.
22. §5 summary column `max 680 pt, centred on the canvas` → max 560 pt on `--page`; streak card `sunken, 26 pt radius` → `--fill`, 24 pt (`--r-card`), 16×20 padding, 28 pt value; streak rules for weekly `once`/`twice`/`n times`; the summary line's part definitions and digits above ten; note reading truncation (27 + `…`, UTF-16 length); race row: the web takes the first matching participation, `A challenge` fallback, ordinal rule, month in locale; undo strip shown only for the same occurrence and a tracker in the check-in.
23. §7.1 `timesNote` generalised (`once | twice | n times`, `one | n`; only for a stored `times` check-in; hidden under an error).
24. §8.2 amount/count: ADD applies only to an **amount** with a sum reach goal and never in edit; count is always SET and starts at the day's value plus one step; start-value and pick rules; rating ≤7 → `RatingInput` else a ≤6-column grid, ≤11 options, name as typed; the `, {long day}` toast suffix applies to all four number kinds (was listed only on amount/count).
25. §11.1 typeahead "`searchActorsTypeahead` limit 6, PDS" → an unauthenticated GET to the public Bluesky AppView (`AppViewService` base, configurable), any error → none; list label `Suggested handles`; announcement 400 ms after results.
26. §9.1 `IdeaShape` pseudo-code (`kind: yes-no|count|…; unit?: String`) did not compile → valid `@Generable` Swift with a nested `@Generable enum Kind`, marked app-target only (`FoundationModels` is unavailable on Linux, so never in TrackerKit).
27. Header: `useNumberEntry`, `useArmedClock` listed as used → unused anywhere in the web app (dead hooks, no port); §16 `ArmedClock` removed and `ClockWords` given its verified outputs (`formatDurationPadded`: `0m`, `42s` under a minute, `1h`).

### Added

- §1.2 the missing movers (`openNewChallenge`, `openNewGroup`, `openTrackerHistory`, legacy aliases, `openCheckinDone` replace default, hints, `false` before the router exists).
- §2.2 extra path builders/constants, exact fallback paths, the `encodeURIComponent` parity trap (DID colons become `%3A`; Apple Foundation's `.urlPathAllowed` keeps them, corelibs on Linux doesn't) with a `jsURIComponent` character set and `encodeURIComponent` function, compiled with `swiftc -swift-version 6 -strict-concurrency=complete` on Linux and checked against node's output; `tabForPath` edge rules and verified vectors; `recordTarget` vectors.
- §2.6 sync-word precedence with a verified vector.
- §11.1 the `signInErrorWords` regex table, `handleProblem`/`cleanHandle`/`returnPathFor` vectors.
- §11.2 the four PDS hosts with their exact `host` URLs (`https://selfhosted.social` has no hyphen while the name does), the generic-error mapping, the Sign in link target.

### Cross-spec conflicts (noted, not resolved)

1. Composer registry: 02-store `ComposeRequests.setHandler(_:)` vs this file's old `TrackerStore.setBskyComposeHandler` (reworded here to point at 02).
2. Sync state type: 02-store `SyncStatus` (TrackerKit `@Observable`) vs this file §2.6 and 13 `SyncState`; this file's view is `SyncStatusView`.
3. Check-in device settings: 02-store `CheckinDeviceStore` (the UserDefaults store) vs this file's `CheckinDevice` (used for the store in §2.12, §3.1, §4.7, §16) vs 04-utils-core `struct CheckinDevice` (one check-in's `{ times, window, remind }`).
4. Onboarding replay: 02-store `OnboardingState.show()/close()` vs this file and 13 `OnboardingStore.open()`.
5. Auth: 03-services `AuthSession` vs this file §11 `AuthModel`.
6. Reminders: 03-services `ReminderCenter` + `LocalReminderPlanner.plan` (all one-shot calendar triggers, the earliest 60 in 7 days, `threadIdentifier` `checkin-<id>`, `userInfo["url"]`, title `Time for your {name} check-in`, permission granted includes `.ephemeral`) vs this file §7.4 `ReminderScheduler` (repeating triggers per time × weekday for `times`, one-shots for random, title `{Evening check-in}` + hero words body, "under 64") and §1.3 `userInfo["path"]`.
7. First-run typed ideas: this file's `IdeaShape` vs 22-foundation-models `TrackerIdea` (22 §11.2 says it replaces `IdeaShape`).
8. `AppRoute.activity(did:, rkey:)` here vs 13 `.activity(uri:)`.
9. `FlowRoute.newTracker(step:)` here vs 12 `.newTracker(step:, kind:, startIn:)`.
10. `ToastCenter.push`: here `push(message, type:, ttl: 3.5s, action: (label, handler)?, dismissible:)`, ttl 0 sticky; 02 `push(_:_: ToastKind, ttl: Duration? = .milliseconds(3500), action: ToastAction?, dismissible:)`, nil or zero sticky.
11. Ownership of pure modules: §16 re-lists `CheckinModel`/`CheckinFlow` (owned by 04, `Util/Checkin/*`), `HomeModel`, `TrackerPageLog`, `LandingModel`, `ImagePrep` (owned by 05), `Permalinks`, `ShareCompose` (owned by 06); 05 also notes `PrivacySentence` exists in both `CheckinFlow` and `TrackerPageLog`. Treat §16 as a usage map, not a second definition.

### Residual concerns

- `dateLine` / `longDate` / `untilWords` / `weekdayName` follow the user's locale on the web (the artboards are en-GB: `Sunday 18 October`); `weekdayOf` in `homeModel` is always English. A Swift `Date.FormatStyle` in en-US gives `Sunday, October 18`: decide whether to pin en-GB ordering for parity with the artboards.
- `useMinute` ticks 60 s after mount, not on the minute; `TimelineView(.everyMinute)` aligns to minute boundaries, so "within the hour" flips can differ by up to a minute from the web. Harmless, but snapshot tests must inject `now`.
- The web marks a tracker shared on any composer post naming it (including a settings preview), which silences its later first-run preview. Ported as is; worth an owner look.
- Log sheet: editing a session toasts `Saved the session` without checking the write's result (every other branch checks `ok`). Ported as is.
- `HomeToday`'s Stop uses `stopClock()` + its own toast while the strip and one-tap use `stopClockWithToast()`; same words, two code paths: keep one in Swift.
- Only D1 among the artboards was viewed directly; visual claims for D0a, D0b, D1b, D2, D2b, D2c, D3, D4b, DD1, DD2 were checked against the CSS modules and primitives, not the PNGs.
- The design-system details this file only references (Ledger cell sizes, CheckinCard anatomy, RatingInput geometry) were spot-checked, not exhaustively; 10-design-system.md owns them.

## Update log (2026-11-22: web 80b1978 → 71efad6)

Brought up to date with the web at HEAD (PRs #158 to #164) for everything
this file covers. Each change was read in `git diff 80b1978 HEAD` and in the
code at HEAD; vectors marked "node at HEAD" were computed by running the JS
at HEAD with Node 22 from scripts in the session's scratch directory (a
loader replaced `import.meta.env`; private helpers such as
`BootScreen.jsx#shapeOf`, `LogSheet.jsx#pickerEmpty`/`emptyWords`/`repeatWords`
and `HomeCheckins.jsx#letGoWords` were evaluated from their source text,
unchanged, against their real imports). Nothing was written to the repo but
this file.

### Sections changed

| Section | What changed | Web source it now follows |
|---|---|---|
| Header, §1.1 | scope rows for the public layout, boot places, focus, transitions, `loadErrorStore`/`useLoadRetry`; hook list (`useRemindersLive`, `useSignedOut`, `useDocumentTitle`, `useLoadRetry`, `useJoinedChallenge`, `useFriendsAppView`, `useYouBack`); new files `PublicLayout`, `PublicBar`, `SignedOut`, `LoadErrorCenter`, `LoadRetry`, `RouteFocus`, `BootPlaces`, `RecordRoute`; `LandingSampleTile` for the removed `SampleMoodCard` | `src/app/**`, `src/hooks/**` |
| §1.2 | back rule with `isPushed`/`FIRST_OF_VISIT` (natively the built stack); `openTracker(…, madeToast:)` and its `RouteHints` entry | `nav.js`, 12 §1.2 |
| §1.3 | URL order: `CallbackQuery.stripped`, then `captureRef`, then `AppLinks.shareDestination` for `/s`, then `RouteParser`; the four OAuth params never read; crafted addresses (malformed escapes, empty segments, `/profile/Edit`) | `nav.js#decodeSeg`, `permalinks.js`, `oauth-client-backend.js#CALLBACK_PARAMS`, 03, 06 |
| §2.1 | phase table: flow boot (`flowBootShape`), shell or bare (`bootChrome`), signed-out views; `BootShape` and every page's loading shape; offline boot's sync pill only for pending changes; update gate (#164) not ported | `gate.js`, `AppRoot.jsx`, `BootScreen.jsx`, `BootPlaces.jsx` |
| §2.2 | `tabForPath` malformed-actor rule (+ vectors), `flowOf`, `groupPagePath`, `profilePath` tabs, `RecordUriState`, `RouteParser.Me`; old `tabForPath`/`recordTarget`/path vectors re-run, unchanged | `nav.js`, `RecordRoute.jsx`, `useRecordUri.js`, `useResolvedDid.js` |
| §2.3 | `AppInfo.name`; current place `.isSelected` on sub-pages too; sidebar text via `dueSoon` (p618 fix shipped, vectors); focus to §2.17; page titles as navigation and scene titles | `Shell.jsx`, `Sidebar.jsx`, `useNextCheckin.js`, `useDocumentTitle.js` |
| §2.4, §2.5 | `ScreenHeader sync: false`; FocusBar exit name and `aria-keyshortcuts`; `surfaceTone` on the check-in cover | `Screen.jsx`, `FocusBar.jsx`, 10 |
| §2.6 | `SyncWords.shown` with `waited`/`waitInterval` (+ vectors); signed out draws nothing; `Updating the app` not ported | `syncWords.js`, `SyncStatus.jsx`, `syncStore.js` |
| §2.7 | not drawn signed out; `useFocusClear` needs no port | `RunningClock.jsx`, `useFocusClear.js` |
| §2.8, §2.9 | overlays refused signed out (`NEEDS_ACCOUNT`); composer blocked while `needsSignIn` | `OverlayHost.jsx`, `overlays.js`, `useBskyCompose.js` |
| §2.10 | `hold(_:_:)`, `actionTTL`, `isShowing(_:)`; staying toasts' room and the check-in's top placement; LayoutChanged on dismissal; `Messages`; SignInPrompt offline words; LoadErrorPrompt offline words, `retrying`, `needsSignIn`, card hand-off, settle delay | `Toaster.jsx`, `toastStore.js`, `SignInPrompt.jsx`, `LoadErrorPrompt.jsx`, 02, 10 §9.7 |
| §2.11 | celebration retraction (GoalWatcher, Celebration); dropped list adds the update gate, `PageTransitions`, `preloadScreens` | `GoalWatcher.jsx`, `Celebration.jsx`, `celebrationStore.js` |
| §2.14 | "Your changes are kept" only when changes can exist; offline chunk branch not applicable | `RouteError.jsx` |
| §2.15 (new) | signed-out public pages: the iOS ruling, `isSignedOut`, `signedOutView`, `publicPageOf` (+ vectors), `AppRoute.isPublic`, `PublicLayout`, `PublicBar` on iPhone and iPad, the sign-in round trip, Back on a cold visit, booting | `gate.js`, `nav.js`, `PublicLayout.jsx`, `PublicBar.jsx`, `useSignedOut.js`, spec §6, data-map §5.7 |
| §2.16 (new) | `LoadErrorCenter`, `LoadRetry` and who uses them | `loadErrorStore.js`, `useLoadRetry.js`, `useRetryFocus.js` |
| §2.17 (new) | focus after navigation, Back to the opener; the touch rule for fields | `useRouteFocus.js`, `mobileAutofocus.js` |
| §2.18 (new) | page transitions mapped per 10 §5.5; TrackerKit `PageTransition` (+ vectors) | `pageTransition.js` |
| §3.1 to §3.3 | `remindersLive` (the iOS rule), `loadedBefore`; rail only once loaded; failed card offline variant and busy Try again; AllArchived text; offline-first condition | `useHomeModel.js`, `useRemindersLive.js`, `Home.jsx` |
| §3.4, §3.5 | let-go toast word joiner (+ vectors); reminder words via `remindersLive`; toggle's one name; Open is the row's link; D-8 text | `HomeCheckins.jsx`, `oneTap.js`, `HomeToday.jsx`, `constants/spaces.js` |
| §3.6 | `friendsQuiet` order with `failed` (+ vectors), app-wide `live`, card Try again and focus, strip icon, reconnect re-read | `homeModel.js`, `useHomeFriends.js`, `HomeFriends.jsx` |
| §3.7 | ledger targets: owner kept 37 px on the web; port keeps 44 pt (open) | spec §10.12 |
| §3.8 | `useJoinedChallenge` (group challenges included), board ranking, loading, offline, failed with Try again and focus, waiting words, days boards, `rankLine` over `gapWords` (+ vectors) | `HomeChallenge.jsx`, `useJoinedChallenge.js`, `homeModel.js`, `groups.js` |
| §4.1, §4.2, §4.7, §4.8 | one screen for every phase on the dark surface; phases `unloaded`, `unread`; `missing` only once the record is known; `lost` words and focus; `retry()` semantics; reminder words via `remindersLive`; question described `Question n of m`; context labelled `About {Name}`; return to the summary naming the card | `Checkin.jsx`, `useCheckinFlow.js` |
| §5 | page title and hidden h1 prefix; failed and unread cards; loading while unknown; missing text; reopened row focus; race row via `useJoinedChallenge` | `CheckinDone.jsx` |
| §6, §7 | back names the real parent (shipped); `LoadRetry` Try again; ordering leaves with one row; phone actions stacked; setup's retry removed; `remindsHere` iOS rule | `Checkins.jsx`, `CheckinSetup.jsx`, `useCheckinSetup.js`, `useYouBack.js` |
| §8 | picker's empty reasons and words (+ vectors), feet, focus after picking; form repeat words (+ vectors); the sum-goal rule decided | `LogSheet.jsx`, `trackerPageLog.js`, spec §6 |
| §9 | sync words in the top row (`useSyncFit`); step transitions; ends on the link it opened on; foot status always mounted; disclosure dropped; Edit profile vocabulary settled | `FirstRun.jsx`, `SetupStep.jsx`, `useSyncFit.js` (removed from the web on 2027-01-01, 00's I-160) |
| §10 | rewritten: the landing as a board, `LandingModel` `{ moment, sample, tiles, challenge }` (+ vectors), iPad grid, `from` carried; `DataLevelsView` landing-only with the new space text | `Landing.jsx`, `landingModel.js`, `DataLevels.jsx`, spec §6 "Landing" |
| §11 | AuthFrame inset; callback per A1; `returnTo`; `What is Ethogram?` carrying `from`; `NO_HANDLE` and how a problem is said; `login(…, redirectPath:)`; `returnPathFor` rules (+ vectors); host row names with the value; Create an account's Sign in always `/sign-in` | `SignIn.jsx`, `CreateAccount.jsx`, `AuthFrame.jsx`, `authWords.js` |
| §15 | the p618 list replaced by where each shipped fix is specified | P6.18 (#158) |
| §16 | rows for `GatePhase`, `SyncWords.shown`, `RouteParser`/`PageTransition`, `HomeModel`, `NextCheckin`, `LandingModel`, `AuthWords` | as above |

### Checked and found unchanged

`app/keyboard.js`, `app/theme.js`, `app/routes.jsx`, `Composer.jsx`,
`effects/ReconcileTimerWatcher.jsx`, `useBoot.js`, `useStateToast.js`;
`screens/checkin/CardInput.jsx`, `WorkoutForm.jsx`, `NoteSheet.jsx`;
`screens/checkins/Reminders.jsx`; `screens/log/JournalBody.jsx`,
`LogBodies.jsx`; `screens/onboarding/IdeasStep.jsx`, `ProfileStep.jsx`;
`screens/auth/HandleField.jsx` (CSS only); `screens/notfound`,
`screens/shared/TrackerGlyph.jsx`; `config/pdsHosts.js`;
`utils/checkin.js`, `checkinFlow.js`, `checkinSetup.js`, `firstRun*.js`,
`onboarding.js`, `reminders.js`, `shareCompose.js`. Re-run at HEAD and
unchanged: `recordTarget` ×8, `holdsCompose` ×4, the sync-word precedence
vector, `activityPath`/`checkinPath` encoding, `signInErrorWords` ×5,
`handleProblem` ×6, `cleanHandle`, the earlier `tabForPath` vectors. Comment
only: `LevelWatcher.jsx`, `PreferencesSync.jsx`, `duration.js`.

### Not verified

- The native mappings (scene titles, `RouteFocus`, the toast window and its
  room, `ViewThatFits` for first run's top row) are design, not run: no
  Swift was compiled for this update.
- `returnPathFor`'s Swift resolver must be checked against the vectors: the
  web re-serialises the query it keeps through `URLSearchParams`.
- Shape sizes in §2.1 are the web's pixel values read from `BootPlaces.jsx`;
  the PNGs of the boot shapes were not viewed.

## Update log (2026-12-16: web 71efad6 → ddecb23)

Brought up to date with the web at `ddecb23` (Phase 8: units P8.1, metrics
P8.2, private fields P8.3, Areas P8.4, workouts P8.5 and P8.7, routes and
the GPX and FIT import P8.6; then #166 granular OAuth scopes, #167 the toast
fade-out, #168 the legal pages) for everything this file covers. Diffed with
`git diff 71efad6 HEAD` over `src/app/**`, `src/screens/{home,checkin,checkins,log,onboarding,landing,auth,notfound}/**`,
`src/screens/shared/TrackerGlyph.jsx`, `src/state/toastStore.js` and the
hooks this file ports (`useHomeModel`, `useCheckinFlow`, `useAuth`,
`useImageDrafts`, `useOneTap`, `useJoinedChallenge`, `useHomeFriends`), with
the 04 and 05 utils they call read at HEAD for the words (`checkinFlow.js`,
`homeModel.js`, `trackerPageLog.js`, `kept.js`, `completions.js`,
`dataset.js`); read in full at HEAD: `screens/legal/LegalPage.jsx`,
`Privacy.jsx`, `Terms.jsx`, `Contact.jsx`, `constants/legal.js`,
`screens/checkin/WorkoutForm.jsx`, `screens/log/LogBodies.jsx#WorkoutBody`.
Vectors come from the web's own check scripts run at HEAD (Node v22.23.5,
`TZ=Europe/London`, en-US): `check-checkin-flow` 374 of 374,
`check-checkin` 501, `check-welcome` 501, `check-areas` 322 of 322,
`check-trackers` 810 of 810, `check-home` 56 passed 0 failed (under the
scratch stub loader for React), `check-shell` 591 passed and 2 failed
(both `esbuild.build is not a function`: esbuild is not installed here,
nothing to do with the code), `check-sharing` 38 of 39 (the one failure
needs `@vercel/og`, not installed); and from four scratch benches
(`t1.mjs` nav and gate, `t2.mjs` `transitionFor`, `t3.mjs` `areaPath` and
`findOverlay`, `t4.mjs` the sports' words, WorkoutForm's labels,
`routeLabel`, `dayWord`, `challengeStoppedWords`, `SPACE_COPY.notEncrypted`)
that import the real modules at HEAD through a resolve hook stubbing
`react`, `react-router-dom` and `import.meta.env`. Nothing was written to
the repo but this file.

### Sections changed

| Section | Change | Web source at HEAD |
|---|---|---|
| Header, §1.1 | scope rows for `screens/legal` and `constants/legal.js` (not ported as screens), 12's share of `shared/`; hooks `usePartsState`, `usePrivateInputLocks`; files `SafariSheet.swift`, `LegalLinks`, `WorkoutLogBody`; `OverlayHost` draws `.import` | `screens/legal/*`, `constants/legal.js`, `OverlayHost.jsx` |
| §1.2 | `AppRoute.area(uri:)`; movers `openArea(_:replace:)` (+ check-shell vectors), `openImportSheet(_:)`, `openLegal(_:)`; the legal pages are no route | `nav.js#openArea`, `overlays.js#openImportSheet` |
| §2.1 | boot shape vectors for an area's permalink and `/privacy` (`sub`) | `BootScreen.jsx#shapeOf` (unchanged) |
| §2.2 | route table: a plain public folder → `.area` (the redirect to `/trackers?group=folder` is gone), `/space/…` folder or any suffix → not found; `/privacy`, `/terms`, `/contact` → the Safari sheet; `/folder/*` still Trackers; `tabForPath` legal → nil, folder vectors; `recordTarget` folder vectors; `RecordUriState` serves the area too; `AREAS_PATH`, `areaPath` (08), the legal paths | `nav.js`, `RecordRoute.jsx`, `routes.jsx`, `screens.jsx`, `constants/legal.js` |
| §2.8 | `.import` kind and `openImportSheet`; `findOverlay` (+ vectors; no native port needed); `OVERLAY_NEEDS_ACCOUNT` exported and includes `import`; the import's update hold dropped with the other busy flags | `overlays.js`, `OverlayHost.jsx` |
| §2.10 | toast leaving (`LEAVE_MS` 160, timer not animation, `isShowing` false at once, dismissed once); the going transition, not hittable, hidden from VoiceOver, focus moves on at once, room and band ignore it; SignInPrompt's `scope` words | `toastStore.js`, `Toaster.jsx`, `ui/Toast.module.css`, `SignInPrompt.jsx`, `useAuth.js` |
| §2.11 | GoalWatcher's `completionSnapshot(…, partsState:, prev:)`: a goal over a private column waits for the parts | `effects/GoalWatcher.jsx`, `completions.js` |
| §2.15 | `PublicPage.legal`, the `LEGAL_PAGES` rule first; a folder stays behind the sign-in; vectors for the legal paths and an area; `AppRoute.isPublic` false for `.area`; a `.legal` address opens the sheet | `nav.js#publicPageOf`, `gate.js` (comment) |
| §2.18 | transition vectors for the area page and the legal paths (the function unchanged) | `pageTransition.js` |
| §3.1 | `partsState` into the model; recompute on a units change | `useHomeModel.js` |
| §3.5 | today rows: measured readings, a workout's week (`27.5 km this week`, …); So far today: a measured figure, a workout's day distance or `Done`; A new week: measured and workout readings (check-home vectors) | `homeModel.js`, `HomeToday.jsx` |
| §3.6 | a friend's measured amount and workout distance in your units, public columns only | `homeModel.js#friendsToday` |
| §3.7 | the week column measured and a workout's (`Done, 2 runs`, `4 runs`, `4 of 3`) | `homeModel.js#weekFigure`, `kept.js` |
| §3.8 | `readingFormat` and the measured unit; the stopped words (no figure, the note says why) | `HomeChallenge.jsx`, `challengeView.js`, `challenge.js`, `groups.js` |
| §4.3, §4.4 | strip words of a workout; foot hint by sport, `isLiftForm`; card meta measured and a workout's weekly distance; questions and the real no by sport; measured question unit | `checkinFlow.js`, `CardInput.jsx` |
| §4.5 | the measured amount card (display numbers, stored seeds, a units change while up); the workout row (sport-named rows and their figures, Same again keeps stored values); **WorkoutFormView rewritten**: props, columns in the workout's order, Moving time, locked columns, units while up, `Add another run`, validation order with `MOVING_ERROR`, `Log the run` / `Log 2 runs`, `Change the runs`, layouts | `CardInput.jsx`, `WorkoutForm.jsx`, `Checkin.module.css`, `dataset.js`, `workout.js`, `rowLocks.js` |
| §4.6 | strip readings measured and workout; context MiniBars measured | `checkinFlow.js#answerReading`, `Checkin.jsx` |
| §4.7 | the measured write; new rows through `lockedOnce`; linking an imported workout (`importedRowsOn`, one import answers one check-in); the strip never seeded from a linked `auto` answer | `useCheckinFlow.js`, `checkinFlow.js#importedRowsOn` |
| §4.8 | WorkoutFormView accessibility | `WorkoutForm.jsx` |
| §5 | answer values measured and workout; **a workout's route** under its answer's reading (`RouteFigure`, `routeLabel`, the owner's own); the race row measured or stopped; the privacy sentence naming a form's columns (+ vectors); the share line `datasetShareLine` (+ check-sharing vectors) and the post's public route | `CheckinDone.jsx`, `CheckinDone.module.css`, `checkinFlow.js#privacySentence`, `shareText.js`, `fieldPrivacy.js` |
| §8.2 | title `Log a run`; `partsState`; measured amount plan and write (+ vectors); repeat words and the draft's seed; locked columns (`heldText`, `LockedField`); the column privacy line (+ check-trackers vectors); `logLabel` measured and workout; `canSave` and a refused moving time; form toasts by sport; units while the sheet is open | `LogSheet.jsx`, `LogBodies.jsx`, `trackerPageLog.js` |
| §8.3 | photo nouns by sport | `LogBodies.jsx#Photos`, `LogSheet.jsx` |
| §8.4 (new) | a workout's body | `LogBodies.jsx#WorkoutBody` |
| §9.3, §9.4 | the areas line under the times (+ check-areas vectors); the areas written after the trackers (new quietly, a replay's extended, a private tracker left out until its gate is ready, never twice on a retry) | `FirstRun.jsx`, `SetupStep.jsx`, `areas.js`, `firstRun.js#areaWrites` |
| §10.1 | the legal links at the end of the landing | `Landing.jsx`, `Landing.module.css` |
| §10.3 (new) | the legal pages: what the web draws; C-194 (the web pages in an in-app Safari sheet), the URL table, I-74, I-75 | `screens/legal/*`, `constants/legal.js`, 00 I-48, 24 §9.2 |
| §11 | `signInReason` gains `scope`; `hasWriteAccess`/`requestAccess` named as 03's and 12's | `useAuth.js` |
| §14 | the Safari sheet row | as §10.3 |
| §16 | rows: `RouteParser` (`.area`, `.legal`, `LEGAL_PAGES`), `LegalPage`, `OverlayQueue` (`.import`), `ToastCenter` leaving, `Completions` `partsState`, `HomeModel`, `CheckinFlow`, `CheckinFlowEngine`, `TrackerPageLog`, `FirstRun` additions, with the owners (04, 05, 07, 08, 09) named | as above |

**Checked and unchanged.** `app/Shell.jsx`, `Screen.jsx`, `FocusLayout.jsx`,
`PublicLayout.jsx`, `PublicBar.jsx`, `BootScreen.jsx`, `BootPlaces.jsx`,
`Composer.jsx`, `SyncStatus.jsx`, `RunningClock.jsx`, `keyboard.js`,
`theme.js`, `pageTransition.js`, `viewTransitions.js`; the other effects
(`LevelWatcher`, `Celebration`, `LoadErrorPrompt`, `ReconcileTimerWatcher`,
`PreferencesSync`, `useStateToast`); `gate.js` (a comment only: "public"
now includes the legal pages); `screens/home/*` but `HomeChallenge.jsx` and
`HomeToday.jsx`; `screens/checkin/NoteSheet.jsx`; `screens/checkins/*`;
`screens/log/JournalBody.jsx`; `screens/onboarding/IdeasStep.jsx`,
`ProfileStep.jsx`; `screens/auth/*`; `screens/notfound/*`;
`screens/shared/TrackerGlyph.jsx`; `hooks/useImageDrafts.js` (the noun is
the caller's), `useOneTap.js`, `useJoinedChallenge.js`, `useHomeFriends.js`;
`utils/landingModel.js`, `landingSample.js`. Re-run and unchanged:
`tabForPath`'s earlier vectors, `recordTarget` for trackers, entries and
challenges, `flowOf`, `publicPageOf` and `signedOutView` for every earlier
row, `transitionFor`'s earlier cases, `bootShape`'s earlier cases,
`questionFor` and `noLabelFor` for non-workout kinds, `privacySentence`
without column visibility, `repeatWords` for plain forms.

**Not verified.**

- No Swift was compiled for this update: the native mappings (the Safari
  sheet, the toast's removal transition and its focus hand-off, the
  workout grid's `LazyVGrid`, the locked field's VoiceOver reading) are
  design, not run.
- The legal text was read for what it says about the web; whether it is
  complete for the iOS app is the owner's (I-74 asks for the iOS
  facts). `POLICY_DATE` is `December 14, 2026` at `ddecb23`; it moves with
  every change to the words, so nothing in the app quotes it.
- 12's import sheet, area page and `RouteFigure`, and the 07, 08 and 09
  functions cited here, are those specs' to define; this file names them by
  JS name and was not checked against their port text.
- The CSS of the workout card (`Checkin.module.css`, `CheckinDone.module.css`)
  was read for layout only; the PNGs were not viewed (there is no artboard
  for workouts, spec §6 "Workouts").
- `check-shell`'s two esbuild groups (the store bundle, auth `initialize`)
  and `check-sharing`'s OG render did not run here.

### Reconcile (2026-12-17: web ddecb23 → 2ac5180, and what the build found)

Carried to `2ac5180` (#173 P9.1, sign in and several accounts, D-29; #172
the boot reveal) with `git diff ddecb23 2ac5180` over every file this spec
cites: `src/app/{AppRoot.jsx,OverlayHost.jsx,overlays.js,gate.js,screens.jsx,
useBootReveal.js,viewTransitions.js,SyncStatus.module.css}`,
`src/screens/{auth,accounts,landing}/**`, `src/hooks/useAuth.js`,
`src/utils/{signInIdentity,accounts,updateGate}.js`,
`src/services/identityService.js`, `src/constants/legal.js`; and the
rulings 00 §7 and the other specs now hold (C-12, I-5, C-95, C-132,
C-137, C-186, C-214, C-231, I-79, 03 §2.2a,
13 §11.2 and §12.10).

| Section | Change | Rests on |
|---|---|---|
| Scope table | a row for `src/screens/accounts`, `signInIdentity.js`, `accounts.js` | #173 |
| §1.1 | `Screens/Accounts/` (AccountsSheet, AccountFace, IdentityLookup); OverlayHost draws `accounts` | #173 |
| §1.2 | a third hand-off, `openAccounts(intent:)` | `overlays.js#openAccounts` |
| §1.3 | a reminder carries `userInfo["url"]`, not `"path"` | C-12 |
| §2.1 | `.signIn` opens on Welcome back; #172's reveal has no iOS counterpart (no update gate), with what is not ported, and the launch line says the boot view gives way at once; an account change restarts the shell in process; before it, each tab's top screen is asked `canLeave()` | `gate.js#drawnPhase`, `useBootReveal.js`, spec §3.5 and §10.5; 03 §2.2a; C-197; I-79 (b), 12 §10.11 |
| §2.6 | the pill's source reads `AuthSession.offline` | 00 §5 |
| §2.7 | the Live Activity ends on an account change | C-197 |
| §2.8 | kind `.accounts` (payload `intent`), `openAccounts`, five kinds need an account; `closeAllOverlays` on an account change; `findOverlay` not ported, `setOverlayBusy` a no-op, the import sheet's model claims no overlay; `.accounts`' presentation | `overlays.js`, `OverlayHost.jsx` at `2ac5180`; C-186 |
| §2.11 | each effect's per-account state starts over on an account change; the dropped list names the reveal | #173, #172 |
| §2.18 | `revealTransition` not ported | #172 |
| §4.5 | Same again starts from the stored row | C-231 |
| §4.7 | `importedRowsOn` reads stored rows; a Health-linked workout is still asked | C-214 |
| §7.4 | `ReminderCenter` (00 §5); the plan is C-12's (one-shot triggers, 7 days, 60 kept) and the copy I-5's (`Time for your evening check-in`, empty body); reminders follow the account you're in | C-12, I-5, 00 §5; C-197 |
| §9, §9.3, §9.4 | the conditional `health` step, its `joinSentence` words, its seeding; `firstRunAreas` takes the kept idea ids | C-95, 25 §3.1; C-175 |
| §10.3 | `POLICY_DATE` `December 16, 2026` at `2ac5180`; the browser's accounts paragraph joins the web-only phrases (Stripe leaves them: the branch's policy names the App Store too); I-75 notes S0.7's terms; I-48's privacy half still missing | `legal.js` at `2ac5180` and in the working tree |
| §11 | `AuthSession` (00 §5); the native callback is 03 §2.5's (S0.5: https first, the scheme as fallback); `requestAccess([nsid])`; the accounts API the screens read | 00 §5, S0.5, C-132; C-196 |
| §11.1 | rewritten against `SignIn.jsx` at `2ac5180`: the three steps and titles, Top's step Back, Welcome back (busy words, Forget and its clock refusal, the last one forgotten), validation on `normalize` and `classify`, each action's busy words, `Opening your host` and `your host`, an account signed in here at `found`; #173's text corrected: the pending words name the account being left, the sheet's switch reads `Switching`, Add an account's busy words say `the account`; the Accounts bullet now points to §11.3; `SignInIdentity`'s vectors; `cleanHandle` only in `handleProblem` | `SignIn.jsx`, `signInIdentity.js`, `accounts.js`, check-shell at `2ac5180` |
| §11.1 (checked) | `normalize`: a profile link's handle is also stripped of `@` and lower-cased; `signInErrorWords` gains a native-only fifth row, `NATIVE_CONSENT_UNSUPPORTED` or `consent page` → `Your account’s host can’t show its consent page, so the app can’t sign in to it this way.`, with its vector | `signInIdentity.js#normalizeSignInInput`; C-137, `backend/api/oauth/login.js`, node over `authWords.js` |
| §11.3 | new: the Accounts sheet, `AccountFace` and `AccountRow`, `IdentityLookup` | `AccountsSheet.jsx`, `AccountFace.jsx`, `useIdentityLookup.js` |
| §11.3 (checked) | 03's names (`IdentityService`, 03 §3.7; `AccountList`, 03 §3.4); only the profile load is cancelled with the sheet (`checkAccounts()` runs on); `needsRefresh` is no face or no handle; a switch refused while the device isn't offline goes straight to its host (`doSwitch`: no second ask, no host lookup, `Opening your host`; `found` keeps `Switching`), and one answered `offline` moved; the lookup's errors map as `useIdentityLookup.js` does; `leaveCurrent` asks about unsaved changes first | `AccountsSheet.jsx`, `useIdentityLookup.js`, `accounts.js#needsRefresh`, `oauth-client-backend.js#switchTo` at `2ac5180`; 03 §3.4, §3.7; I-79 |
| §14 | the HealthKit row: no `From Health` pick; first run's step; a Health-linked workout still asked | C-95, C-214, C-231 |
| §16 | `OverlayQueue` five kinds, no `findOverlay`; `SignInIdentity` with its value's fields; the accounts list is 03's `AccountList`, `AccountEntry`, `DeviceAccount` (03 §3.4); `LocalReminderPlanner` is 03's, at most 60 kept; `GatePhase` without `drawnPhase` | as above; 03 §3.4, C-12 |

Verified at the working tree, whose `src/` matches `2ac5180` for every file
quoted here but `legal.js` (Node v22.23.5, `TZ=Europe/London`):
`check-shell` 870 passed, 0 failed (the esbuild groups run now),
`check-welcome` 501; a scratch script over `signInIdentity.js` and
`accounts.js` for the words quoted (`notFoundWords`, `openingWords(nil)`,
`hostPageWords(nil)`, `switchPendingWords` with one, three and no account,
`carryOnWords`, `accountMeta`); `backend/lib/push-schedule.js#reminderText`
for `Time for your evening check-in`. No Swift was compiled. A second pass
(the check of this reconcile) read the same files again and ran node over
`needsRefresh` (true without a handle or without an avatar),
`normalizeSignInInput('https://www.bsky.app/profile/Alex.test')` →
`alex.test`, and `signInErrorWords` over the backend's
`NATIVE_CONSENT_UNSUPPORTED` sentence (the generic words today).

### For 00 and the README

**00 §3.14 (router names; 11's).**

1. `AppRoute` gains `case area(uri: String)`: a public folder's
   permalink, any repo's (the screen is 12's: your own folder is its area's
   page, someone else's opens their profile from inside it).
   `AppRoute.isPublic` is false for it. `RouteParser.recordTarget` gains the `.area` target for a folder in
   a public repo with no suffix; a folder under `/space/…` or with any
   suffix is `.notFound`. The `/folder/*` legacy redirect still lands on
   Trackers.
2. `PublicPage` gains `.legal`; `publicPageOf` tests one segment against
   `privacy`, `terms`, `contact` (decoded, lower-cased) first. `.legal` has
   no `AppRoute`: a received legal link presents the Safari sheet (§10.3).
3. `Util/Routing/Paths.swift` gains `Paths.areasPath` (`AREAS_PATH`,
   `/trackers?group=folder`), the legal paths, and `public enum LegalPage:
   String, Sendable, Hashable, Codable, CaseIterable { case privacy, terms,
   contact }` with `path`, `title`, `of(path:)` and `url(_ config:
   AppConfig) -> URL?`. `areaPath` stays 08's.
4. Movers (§1.2): `openArea(_ folderOrUri:, replace: Bool = false) -> Bool`
   (falls back to Trackers grouped by area), `openImportSheet(_ trackerUri:
   String)` (on `OverlayCenter`), `openLegal(_ page: LegalPage)`.
5. `OverlayQueue`/`OverlayCenter`: kind `.import` (payload `trackerUri`),
   `needsAccount` = `compose`, `log`, `report`, `import`.

**00 §4 (files).**

| Path | Contents | Owner | Suite |
|---|---|---|---|
| `Tracker/App/SafariSheet.swift` (app) | `SafariSheet` (`UIViewControllerRepresentable` over `SFSafariViewController`), presented by `openLegal` | 11 | none (UI); a preview |
| `Tracker/Screens/Landing/LegalLinks.swift` (app) | the `Legal` container with `Privacy policy` · `Terms of use` · `Contact`, used by the landing and 13's About section | 11 | none (UI); a preview |
| `Tracker/Screens/Log/WorkoutLogBody.swift` (app) | the port of `LogBodies.jsx#WorkoutBody` (§8.4) | 11 | none (UI); a preview with a Running workout |
| `Util/Routing/Paths.swift` (TrackerKit, existing) | contents add `LegalPage`, `PublicPage.legal`, `areasPath`, the `.area` record target | 11 | `PathsTests` gains the §2.2 and §2.15 legal and folder vectors |
| `Util/Shell/OverlayQueue.swift` (TrackerKit, existing) | `.import`, `needsAccount` | 11 | `OverlayQueueTests` |
| `Tracker/Screens/Log/` row | add `WorkoutLogBody.swift` | 11 | |
| `Tracker/Screens/Landing/` row | add `LegalLinks.swift` | 11 | |
| `Tracker/App/` rows | add `SafariSheet.swift` | 11 | |

No renames for 00 §5. 02 is asked for `ToastCenter`'s `leaving` (a toast
field), the 160 ms removal and `isShowing` false while leaving (#167), and
the engine's effects protocol gains `privatePartSpace()` and the check-in
records read for linking (§4.7).

**Proposed rulings.**

- **C-194 The legal pages are the web's, in an in-app Safari sheet.**
  The app does not port `legal.js` or draw `LegalPage.jsx`. `openLegal`
  presents `SFSafariViewController` on `AppConfig.privacyPolicyURL`
  (Privacy policy), `AppConfig.termsURL` (Terms of use) or
  `{webAppURL}/contact` (Contact), from the landing's foot, Settings'
  About section (13) and the Support sheet's link row (24 §8.2; owners
  11, 13, 24, settled by the fold). With no `privacyPolicyURL` (Debug only; Release fails
  without it, 24 §9.2) the Privacy policy link is left out. Reasons: one
  live policy, changed on the web with `POLICY_DATE`, never stale in a
  binary; the web text is browser-specific and false on iOS; I-48 already
  puts the iOS sections on that one page, which App Store Connect also
  links.
- **C-195 A received legal link opens the sheet; the site's
  association file should not claim the legal paths.** When I-7 adds
  `apple-app-site-association`, it leaves out `/privacy`, `/terms` and
  `/contact` so Safari keeps them; a link that reaches the app anyway
  (`publicPageOf == .legal`) presents the sheet over the current screen,
  or over the landing signed out.

**Owner questions.**

- **I-74 How iOS shows the legal pages.** (a) the web pages in an
  in-app Safari sheet; (b) a native rendering of `legal.js` ported as
  TrackerKit data (offline, but a release per policy change and its own
  iOS text); (c) the Safari app. **Default (a).** Either way the web
  policy must add the iOS facts (the HealthKit opt-in, local reminders
  rather than push, the session in the Keychain, App Store purchases, and
  "Accounts on this device" said of the app as well as the browser: the
  same public fields in the app's storage, a token per account in the
  Keychain, until forgotten in Accounts) and move `POLICY_DATE` before
  submission. Touches 11, 13, 24, 25.
- **I-75 Which Terms of use iOS links** (refines I-48's terms half
  now that the web has its own `/terms`, #168, written for Stripe
  supporters). (a) Apple's standard EULA, `TRACKER_TERMS_URL`'s default;
  (b) `{webAppURL}/terms` once it covers App Store purchases, set through
  `TRACKER_TERMS_URL`, with App Store Connect's License Agreement to match.
  **Default (a).** Touches 11, 13, 24.

**Build-plan items.**

- The `.area` route lands with 12's area page (P8.4 port); until then
  `recordTarget`'s `.area` may push `.notFound`, never the old redirect.
- WorkoutFormView's rewrite, `WorkoutLogBody` and the measured amount card
  come after 07's figures, 08's locks (`usePrivateInputLocks`,
  `rowLocks`) and 09's workout model; the check-in's imported-workout
  linking after 09's import writes `auto` rows (and, if 20's HealthKit
  workouts are written as `auto` non-backfill rows, they link the same
  way: 20 to confirm).
- The `.import` overlay after 12's import sheet and 09's readers.
- The landing's legal links and Settings' About need 24 §9.2's
  `TrackerTermsURL`/`TrackerPrivacyPolicyURL` keys and a published
  `/privacy` page with the iOS facts (I-48, I-74) before the first
  TestFlight build that shows them.

**Verification (adversarial), 2026-12-16.** A second pass, by a reader who
did not write the update, checked about 170 concrete claims in this file
against the JS at `ddecb23`: every `git diff 71efad6 ddecb23` hunk in scope
(`src/app/**`, `useCheckinFlow`, `useHomeModel`, `screens/{home,checkin,log,
onboarding,landing,legal}/**`, `constants/legal.js`) was read and found in
the spec; strings, constants and branches were read at that commit; and the
vectors were re-run on a `git archive ddecb23` export (Node v22.23.5,
`TZ=Europe/London`, en-US), so no working-tree edit could leak in:
`check-home` 56/0, `check-checkin` 501, `check-checkin-flow` 374,
`check-areas` 322, `check-trackers` 810, `check-workouts` 672,
`check-welcome` 501, `check-shell` 591 with the same two esbuild failures,
`check-sharing` 38 of 39 (the OG render), plus four benches over `nav.js`,
`gate.js`, `overlays.js`, `areas.js`, `pageTransition.js`, `BootScreen.jsx`,
`workout.js`, `challenge.js`, `trackerPageLog.js` and `challengeView.js`.
The branch's head has since moved past `ddecb23`; within this file's scope
only `constants/legal.js`'s words and date differ, and this file is pinned
to `ddecb23`. Corrections made in place:

- §3.8, §5: the stopped words name what went private, `{Label} is private
  now, so {Ride} doesn’t count here.` (`Heart rate is private now, …`);
  `What it counts is private now, …` only when the status has neither a
  label nor a key.
- §1.1, §1.2, For 00 item 1: `.area` and `openArea` cover any public
  folder (`areaPath` is not limited to your own repo; 12's page sends
  someone else's on to their profile); the descriptor is nil when passed as
  a record.
- §2.11: a held tracker with no value in `prev` is left out of the
  snapshot, and a project whose linked step's goal waits for the parts
  waits too.
- §4.5 amount card: the start is `amountStart`, which on a measured tracker
  is `amountSeed`'s display (0 when nil); the seed keeps the stored integer.
- §4.5 workout row: Same again logs the last session's stored `fields` as
  they are; `seeds` serve Change it first's form, not Same again.
- §4.5 WorkoutFormView: any edit in the form clears the moving-time mark
  and the error line; a column that unlocks reads the row as the store
  holds it now (by rkey in `seeds`), and the row's seed moves to it.
- §5: a workout's route is a thumbnail under the reading at the row's
  trailing end, the row growing to hold it with its parts on the first
  52 pt line; not beside the value.
- §5 share line: the count (`3 rows`) only when the naming column is off
  your profile or private, or the tracker is in a space; no naming column
  or an empty cell reads `Row {i}`; a workout's distances are summed with
  every row counted, no row saying how far is the count, and a sport the
  app doesn't know reads its row or `… across 2 workouts`.
- §8.2: when the locks change, or the edited row changes in the store, a
  locked column shows what the row holds (the edited value, empty for a new
  row) rather than always emptying; an unlocking one takes the edited row's
  value; the workout body shares this.
- §8.2, §16: `titleFor` is private in `trackerPageLog.js`; cited as
  `sheetHeading` (its private `titleFor`).
- §8.4: the workout grid is two to a line at every size (no phone-only
  rule); every type but number, duration and none, rating included, takes
  the whole line; the missing-required example is generic, since no workout
  column this app makes is required.
- §9.4: `areaWrites`' rules (a missing tracker dropped, a group-space one
  or a personal-space one without the part space dropped silently, an area
  under two members not written, the replay's area matched by name case
  and spacing aside and recorded as done even with nothing to add).
- §10.3: the Contact page holds the email, Report in the app, the 30-day
  reply to privacy requests and the postal address; `POLICY_DATE`'s
  `December 14, 2026` is pinned to `ddecb23`, not to "HEAD"; `termsURL`,
  `privacyPolicyURL` and `webAppURL` are already in 00 §4's
  `Net/AppConfig.swift` row.
- Update log: the §5 row says the route is under the reading.

Checked and right as written: the route table, `publicPageOf`,
`signedOutView`, `tabForPath` and `recordTarget` vectors (legal paths in
any case, encoded, with a trailing slash or a query; `/privacy/x`,
`/legal`, `//privacy`, `/privacy-policy` to the sign-in); `AREAS_PATH`;
`OVERLAY_NEEDS_ACCOUNT` and `findOverlay`; the `openArea` vectors;
`transitionFor` and `shapeOf` for an area and `/privacy`; the toast's
`LEAVE_MS` 160 and its fade; SignInPrompt's `scope` words; every sport's
question, no, title, button and count words and the unknown sport's;
`routeLabel` and `dayWord`; `logLabel` metric and imperial; `MOVING_ERROR`;
`SPACE_COPY.notEncrypted`; the column labels and `orderedColumns`;
WorkoutForm's props, legend, submit labels, validation order, locked field
and layout; the measured picks, plan and writes; Home's, the cards' and
the summary's measured and workout readings; the eight `privacySentence`
and the `privacyFor` vectors; the challenge card's measured reading; the
landing's `Legal` nav and its place; first run's areas order and its line.
00 consistency: the new basenames (`SafariSheet`, `LegalLinks`,
`WorkoutLogBody`) are unique across the specs, `LegalPage`'s conformances
follow 00's `Place`, 07, 08 and 09 are cited by spec and JS name with no
section numbers, and no final C or I number was invented.

Still unverified: no Swift was compiled; the PNGs were not viewed;
`check-shell`'s esbuild groups and `check-sharing`'s OG render did not run
(neither esbuild nor `@vercel/og` is installed here); the React effects
(the lock-change effects, `useCheckinFlow`'s linking, the toast's timer)
were read, not run, since the benches stub React; and 07, 08, 09 and 12's
port text was not cross-checked, only the JS they port. The "For 00 and the
README" items stand, with item 1's wording corrected as above.

**Added by the reconcile (2026-12-17, web `2ac5180`).**

*00 §3.14 (router names; 11's).* `OverlayQueue`/`OverlayCenter` gain kind
`.accounts` (payload `intent: AccountsIntent?`, one case `.add`) and the
mover `openAccounts(intent:)`; `needsAccount` = `compose`, `log`,
`report`, `import`, `accounts`. `findOverlay` is not ported and
`setOverlayBusy` is a no-op (C-186).

*00 §4 (files).*

| Path | Contents | Owner | Suite |
|---|---|---|---|
| `Tracker/Screens/Accounts/AccountsSheet.swift` (app) | the Accounts sheet (§11.3) | 11 | none (UI); previews: one account, three with one signed out, editing, the pending ask |
| `Tracker/Screens/Accounts/AccountFace.swift` (app) | `AccountFace` and `AccountRow` (§11.3) | 11 | none (UI); a preview |
| `Tracker/Screens/Accounts/IdentityLookup.swift` (app) | the port of `useIdentityLookup.js` (one at a time, 450 ms at least) | 11 | none (UI) |
| `Util/Auth/SignInIdentity.swift` (TrackerKit) | the port of `utils/signInIdentity.js` (§16) | 11 | `SignInIdentityTests` (§11.1's vectors) |
| `Util/Auth/AccountList.swift` (TrackerKit) | the port of `utils/accounts.js`, the list and its words (§16): `enum AccountList`, `AccountEntry`, `DeviceAccount` | 03 (C-196; 03 §3.4 and its own §4 row agree) | `AccountListTests` (check-shell's "auth · the accounts on this device, pure" group) |
| `Util/Shell/OverlayQueue.swift` (TrackerKit, existing) | `.accounts`, `needsAccount` five kinds | 11 | `OverlayQueueTests` |
| `Tracker/App/Overlays/OverlayHost.swift` row | presents `.accounts` | 11 | |

*00 §5 (renames).* None new: this file now says `AuthSession` and
`ReminderCenter`, as 00 §5 already maps.

*00 §6.4 (pitfall).* An account change is not a relaunch on iOS: every
`@Observable` that holds per-account state (the effects' baselines, the
overlay queue, the router's paths and hints, a first run in progress, the
Live Activity, the reminder plan) keys it by the active DID or starts over
when 03's `AuthSession` changes it; nothing of one account may be said,
posted or scheduled under the next.

*Proposed rulings.*

- **C-196 P9.1's layers on iOS.** 03 owns the accounts in
  `AuthSession` (a token per DID in the Keychain, the list in the app's
  defaults, public fields only, twelve kept; `accounts`,
  `switchAccount(_:leavePending:to:)`, `unsyncedChanges()`,
  `signOutAccount(_:discardClock:)`, `forgetAccount(_:)`,
  `checkAccounts()`), the port of `services/identityService.js`
  (TrackerKit `Services/IdentityService.swift`, `IdentityService`:
  `resolveSignInIdentity`, `resolveSignInHost`, `loadAccountProfiles`),
  and `Util/Auth/AccountList.swift` (the port of `utils/accounts.js`, its
  words included, since 13's Accounts row and Sign out use them too). 11
  owns `Util/Auth/SignInIdentity.swift`, the sign-in's steps (§11.1) and
  `Screens/Accounts/` (§11.3, opened by `openAccounts`). 13 owns the
  Accounts row and Sign out's `carryOnWords` line, and points at 11 §11.3.
  Reason: the list is `AuthSession`'s state, and the screens only read it;
  one sheet, drawn where the overlays are. Owners 03, 11, 13.
- **C-197 An account change starts the app over in process, and
  reminders follow the account you're in.** When the active DID changes (a
  switch, an added account, a sign-out that carries on), the shell does
  what the web's reload does (§2.1): every overlay closes, held ones too;
  the cover goes; the paths empty; the app lands on Home (Welcome back's
  `to` excepted); the effects' per-account state starts over (§2.11); the
  running clock's Live Activity ends (§2.7). Before it runs, each tab's top
  screen is asked `canLeave()`, and one with unsaved changes asks its own
  leave question (I-79 at its default (b), the web's
  `beforeunload`). Reminders (§7.4): only the active account's check-ins
  are planned; a change removes every `checkin.*` request, pending and
  delivered, and plans the new account's;
  each account's device settings stay keyed by DID. Reason: 03 §2.2a makes
  the switch a store swap, so every per-account state must be named; local
  notifications have no endpoint to own, so the web's one account per
  browser (spec §10.32) need not carry over, and a tap always opens a
  check-in of the account you're in. The shell's start-over, the
  reminders and the Live Activity are each a row of 02's account-change
  hub (02 §3.10, C-129), run at its `leaving` and `arrived`, never
  by watching `store.did`. Owners 02 (the store's rebind, the hub), 03
  (`AuthSession`, `ReminderCenter`), 11, 21 (the Live Activity).

*Taken from others.* C-137: `signInErrorWords` gains a native-only
row, `NATIVE_CONSENT_UNSUPPORTED|consent page` (i) → `Your account’s host
can’t show its consent page, so the app can’t sign in to it this way.`
(§11.1; 11's call, as 03 asks); as the fold amended it, `login` never
throws, so SignInPrompt (§2.10) reads `authError` once it returns and
toasts `signInErrorWords(authError)`, not the web's `Couldn’t start
signing in.` I-79 at its default (b): before an
account change, each tab's top screen is asked `canLeave()` (§2.1, §11.3).

*Owner questions, changed.* I-74 and I-75 keep their
defaults. The branch's `legal.js` (S0.7) now covers App Store support in
the policy and the terms, so I-75's (b) is open once that text is
live on the web; the policy still lacks the HealthKit opt-in, local
reminders and the Keychain, and since `2ac5180` its accounts paragraph is
worded for a browser (§10.3).

*For other specs.* 13 already points its `accounts` row at §11.3 and
carries a sign-out on as `next` (13 §11.2, §12.10, as reconciled). 03
names `SignOutCoordinator.switchStores(to:)` for the swap, and its Swift
`AuthSession` now has the accounts API the screens read (03 §3.4,
C-136); its §2.2a still says 11 §11.1 has the screens, where the
sheet is §11.3. 03's switch and sign-out wait for 11's `canLeave()` ask
(I-79). 12's I-79 says 11's check-in setup draft "is in the
same place": it is not, since §7.1 asks on a tab switch. 10 lists
`--dur-reveal` as not ported (10 §5.5), as 11 needs (#172, §2.1).

*Build-plan items.*

- The sign-in's steps and the Accounts sheet after 03's accounts API and
  identity service (C-196); Welcome back can ship with the sign-in
  before the sheet.
- The in-process swap (C-197) after 02's store rebind and 03's
  per-account reminder plan; its test drives a switch with a held composer
  request, a check-in cover open, a Live Activity running and reminders
  planned, and checks none survives into the next account; and that a
  tracker's settings with unsaved changes asks first (I-79).

### Update (2026-12-17: web 7ad3c23, #177's rest and #176)

Carried to `7ad3c23` (main) with `git diff 2ac5180 9c1794f` (#177, P9.2
and P9.3, D-30) and `git diff 3ecea517 7ad3c23e` (#176, P10, D-31, and
the scroll edges) over every file in this spec's scope they touch:
`src/app/{overlays.js,OverlayHost.jsx,PublicBar.jsx}`,
`src/app/effects/GoalWatcher.jsx`, `src/hooks/{useOneTap.js,
useJoinedChallenge.js}`, `src/screens/home/HomeChallenge.jsx`,
`src/screens/checkin/{Checkin.jsx,CheckinDone.jsx}`,
`src/screens/checkins/CheckinSetup.jsx`,
`src/screens/onboarding/FirstRun.jsx`, `src/screens/landing/Landing.jsx`,
`src/constants/legal.js`; and, read for what they hand these screens,
`src/utils/{oneTap.js,homeModel.js,trackerPageLog.js,completions.js}`,
`src/screens/library/LibrarySheet.jsx`, `src/hooks/useLibrarySheet.js`,
`src/ui/ScrollFoot.jsx`, and the foot styles of each `ScrollFoot` caller.
`FocusLayout.jsx` and the flow engine (`useCheckinFlow.js`) are unchanged.

| Section | Change | Rests on |
|---|---|---|
| Header | Update (2026-12-17, web `7ad3c23`): the file follows `7ad3c23`; scope rows for `src/screens/library` (14's) and the scroll edges (10's); a paragraph naming where #177 and #176 reach these screens | `git diff 2ac5180 9c1794f`, `git diff 3ecea517 7ad3c23e` |
| §1.1 | Update (2026-12-17, web `7ad3c23`): `OverlayHost` draws `library` (14's `LibrarySheet`) | `OverlayHost.jsx` |
| §1.2 | Update (2026-12-17, web `7ad3c23`): a fourth hand-off, `openLibrarySheet(_:uri:film:)`, `film` 14's `FilmWork` | `overlays.js#openLibrarySheet`; 14 §3.4, §3.10 |
| §2.3 | Update (2026-12-17, web `7ad3c23`): the tab bar's scroll edge is the system's; nothing drawn; the pages whose foot hides the tab bar, and the two sticky Saves (a check-in setup's, a tracker's settings') that sit above it | `TabBar.jsx` `watchContentOver`; `Checkins.module.css` and `settings/Settings.module.css` `.save`; `data-tabbar="off"` in `Tracker.jsx`, `Challenge.jsx`, `Groups.jsx`, `EditProfile.jsx`; 10 §6.5 |
| §2.5 | Update (2026-12-17, web `7ad3c23`): `FocusScreen` draws no foot; each flow's foot is a `.scrollFoot` (the summary, first run with `hint: step`, New tracker, Start something together); no arrow | `FocusLayout.jsx` unchanged; 10 §6.5 |
| §2.8 | Update (2026-12-17, web `7ad3c23`): kind `.library`, payload `{ trackerUri, uri, film }`, its callers; six kinds need an account (web order, check-shell's sorted list); no busy claim (C-186), the library sheet's hold dropped with the import sheet's; `.library`'s presentation (`.large`, iPad form-sheet); the sheet body's edges are `SheetScaffold`'s | `overlays.js`, `OverlayHost.jsx`, `useLibrarySheet.js`; check-shell L589 group (L602, L606 to L609, L626); C-186; 10 §9.7 |
| §2.11 | Update (2026-12-17, web `7ad3c23`): GoalWatcher's snapshot takes `now`; a checkpoint first reached toasts `{name} reached` or `Checkpoint reached`, the furthest only, the goal alone when met, an edit never a completion; retraction when the checkpoint is no longer reached or gone; the celebration's `kind` dropped; six computed vectors and three retraction cases | `GoalWatcher.jsx`, `completions.js`; 04 §2.18.3; `1113w/watcher.mjs` over check-timeprojgame L592, L605, L680 |
| §2.12 | Update (2026-12-17, web `7ad3c23`): the shell sets `hardwareKeyboard` from `GCKeyboard.coalesced`, without the shortcuts setting; the scroll edges lift while it is true | spec §8; 10 §3.1, §6.5 |
| §2.15 | Update (2026-12-17, web `7ad3c23`): the phone's `PublicBar` is a `.scrollFoot`, still a container named `Sign in or create an account` | `PublicBar.jsx`; 10 §6.5 |
| §3.5 | Update (2026-12-17, web `7ad3c23`): Books and Films show in Today once something counts today; the row's pace after the reading (vectors); Books and Films read the year and never say `automatic`; one-tap rows for Books (`Add`, `Add a book to {name}`) and Films (`Log`, `Log a film in {name}`) open the library sheet | `homeModel.js#trackerSubtitle`, `todayTrackers`; `oneTap.js`, `useOneTap.js`; check-home L1102, L1118; check-library L360 (L381 to L386); 05 §2.10.5, §2.10.6, §2.17; 14 §2.7 |
| §3.8 | Update (2026-12-17, web `7ad3c23`): `useJoinedChallenge` and `whenText` read `Groups.phaseOf` (the last day runs all day); the note's order (gap or waiting, pace, stopped or the check-in line); your pace with the target named, its guards and vectors | `HomeChallenge.jsx`, `useJoinedChallenge.js`; check-home L1159; 06 §2.25, §3.6, §3.7; 04 §2.21.10; 05 §2.10.9 |
| §4.4 | Update (2026-12-17, web `7ad3c23`): the card's meta says where a planned goal stands and its pace, as of the day before; the card passes `partsState`; vectors | `Checkin.jsx`, `checkinFlow.js#cardMeta`; check-checkin-flow L1011, L1055; 04 §2.2.6 |
| §5 | Update (2026-12-17, web `7ad3c23`): the answer rows' pace extra (`pace: true`, `now`, `partsState`), never in the value or the post; the race row active by `phaseOf`; the foot is a `.scrollFoot` | `CheckinDone.jsx`; check-checkin-flow L1055, L1079; 04 §2.2.7; 10 §6.5 |
| §7.1 | Update (2026-12-17, web `7ad3c23`): the Save bar is a `.scrollFoot` (`Palette.page` on a phone, `Palette.canvas` on iPad) | `CheckinSetup.jsx`, `Checkins.module.css` `.save` |
| §8.1 | Update (2026-12-17, web `7ad3c23`): Books and Films are not in the picker; an account with only those reads `itself`; `refusalFor`'s words for them (computed) | `trackerPageLog.js#refusalFor`, `loggableTrackers`; `1113w/refusal.mjs` |
| §9 | Update (2026-12-17, web `7ad3c23`): first run's foot is `.scrollFoot(hint: step)`, `Palette.page` on a phone and the panel's `Palette.surface` on iPad | `FirstRun.jsx`, `FirstRun.module.css` `.foot` |
| §10.1 | Update (2026-12-17, web `7ad3c23`): the landing's phone foot is a `.scrollFoot` | `Landing.jsx` |
| §10.3 | Update (2026-12-17, web `7ad3c23`): `POLICY_DATE` `December 17, 2026` (moved by #174, not by #176); #176's three passages verbatim; S0.7's terms are on main; the browser-worded paragraphs and I-48's missing privacy half restated at `7ad3c23` | `legal.js` at `3ecea517` and `7ad3c23` |
| §16 | Update (2026-12-17, web `7ad3c23`): `OverlayQueue` six kinds with `.library`, no busy claim; `Completions` with `now`, checkpoints and `goalSignature`; `OneTap` under 00's name with `.library`; `HomeModel`'s pace, library year and `phaseOf`; `CheckinFlow`'s `cardMeta` and `answerReading` arguments | as above; 00 §7 name table |
| §1.2 | Reconcile: `openTrackerSettings(_:section:addCheckpoint:)`; with `addCheckpoint` and `section == .goal` it puts the route's `uri` in `RouteHints.addCheckpoint` (a `Set<String>`, a one-shot seed never in the route) for the tracker page's `Add` and `Add a checkpoint`; another section, or no router yet, sets nothing; the settings view takes it once as it appears, only on the Goal section (12 §10.1) | `TrackerBody.jsx#GoalPlan` (`…/edit/goal?add=checkpoint`), `TrackerSettings.jsx` (`addUsed`), `Sections.jsx#GoalSection`, `GoalFields.jsx`, `GoalPlanFields.jsx` (`addOnOpen`); 00 §3.14; 12 §7.14, §10.1 |
| §1.3 | Reconcile: a received `…/edit/goal` link whose first `add` is `checkpoint` sets the same seed (the query not kept in the route); another `add` value, `…/edit` or another section sets none; the sign-in's `returnTo` keeps the query | `TrackerSettings.jsx` (`params.get('add')`, `section === 'goal'`); `permalinks.js#parseRecordRoute`; `authWords.js#returnPathFor` |
| §2.8 | Reconcile: `.library` presents 14 §9.1's `LibrarySheet(trackerURI:, uri:, film:)`; checked against 14 §2.11 and §9.1 as they stand: `openLibrarySheet(_:uri:film:)`, `.large` (the centred form sheet on iPad), no busy claim (C-186), an account needed (never presented signed out, closed on an account change) | 14 §2.11, §9.1; `overlays.js#openLibrarySheet`, `OverlayHost.jsx`; check-shell L602, L606 to L609, L626 |
| §3.1 | Reconcile: `HomeViewModel` passes the minute `now`, the units viewer and the clock's `cal` and `locale` to `HomeModel`'s `rowReading` and `trackerSubtitle` by 05 §3.1's labels | 05 §3.1 (the `Util/Home/HomeModel.swift` row); 00 §3.8 |
| §8.1 | Reconcile: the picker's reading is `BoardTiles.rowReading(t, entries, now:, viewer:, cal:, locale:)` with the sheet's minute `now` | `LogSheet.jsx#Picker` (`useMinute`); 05 §3.3 |
| §1.2 | Reconcile: the mover's paragraph says a received `…/edit/goal?add=checkpoint` inserts the same `RouteHints.addCheckpoint` seed (§1.3 builds it), so the seed's three setters are named where the seed is | `TrackerSettings.jsx` (`section === 'goal' && params.get('add') === 'checkpoint'`); 00 §3.14; 12 §10.1 |
| §3.5 | Reconcile: the one tap is TrackerKit's `OneTap.action(for:entries:running:now:cal:)` (00's name table), called with the model's minute `now` and the `storeClock`'s `cal` for today's day key | `oneTap.js#oneTapFor` (today from `new Date()`), `useOneTap.js`; 05 §2.17, §3.1 (the `Util/Trackers/OneTap.swift` row); C-31 |
| §3.8 | Reconcile: the meta's `whenText` and the pace's `paceLine` take the phase as `ChallengeLifecycle(Groups.phaseOf(v, now:, cal:))`, 06 §3.7's initializer (case for case, never failing; no `rawValue` lookup, no force unwrap); `challengeWindow` spelled `ChallengeReadings.challengeWindow(v, now:, cal:)` | `HomeChallenge.jsx` lines 90 and 153; 06 §3.6, §3.7 (fact 5) |
| §8.2 | Reconcile: each refusal's foot `Close`, and the gone or loading state's (title `Log something`, no description, no leading icon, foot `Close`), follows 10 §9.7: the × stays, both close the sheet, the foot's `Close` carries `.keyboardShortcut(.cancelAction)` and the × none; the foot's `Cancel` the same. The day is `DayPicker(day:date:range: ...today, dateHint:)` over TrackerKit's `DayChoice` (C-25); its hint while `.pick` gives no day; the picked date's start; the entry's day through `TrackerPageLog.logDate(for:picked:now:cal:)` | `LogSheet.jsx` (the refusal and `!tracker` feet, `ResponsiveSheet`'s default `showClose`, `DayPicker` with `max={today}` and `dateHint`, the `picked` state's seed); `trackerPageLog.js#logDateFor`, `dayChoiceFor`; 10 §9.4, §9.7; 05 §3 (`DayChoice`) |
| §11 | Critic (2026-12-18): `AuthSession.hasWriteAccess(_:)` and `requestAccess(_:)` each take a list of collection NSIDs and are 03's (03 §3.4); their caller is 14's book and film sheets (14 §2.11), not 12 | `useWriteAccess.js` (a list, `allowedFor`), its one caller `useLibrarySheet.js` L52 at `7ad3c23`; 00 C-132, §4.1 (`WriteAccess.swift`); 03 §3.4; 12 §10.9 (`useWriteAccess` not called there) |
| For 00 and the README | Critic (2026-12-18): the README bullet places 04's `GoalPace` in K2.2's wave 3 and `Completions` in K2.4a (04 §4 step 11, wave 4), and 14's library sheet in A5.10a | 04 §4 (the step table's row 11; waves 3 and 4); README K2.2, K2.4a, A5.10a |

Verified on the working tree (main at `7ad3c23` for `src/` and
`scripts/`), Node 22 (`/opt/node22/bin/node`), `TZ=Europe/London`:
`check-home` 60 passed, 0 failed; `check-checkin-flow` 415;
`check-timeprojgame` 203 of 203; `check-shell` 872; `check-social-models`
470; `check-library` 119/119 (it pins `America/Los_Angeles` itself).
Every vector above is a bench literal (bench passing) or computed by a
scratch script (`1113w/watcher.mjs`: `GoalWatcher.jsx`'s title and
`completionUndone` over `completions.js`; `1113w/refusal.mjs`:
`refusalFor` over `library.js#libraryConnection`; `1113w/daytext.mjs`:
`goalPace.js#dayText('2026-12-31', 5 Jan 2027)` = `Dec 31, 2026`). No
Swift was compiled.

Reconcile items checked and left: 05's note that the callers of the
blockers, `reachableStep`, `stepValue` and `goalLine(for:)` pass `cal:`
(and `viewer:`, `now:` and `locale:` where they print) asks nothing of
this spec's view models: none of them calls those functions (their web
callers are `NewTracker.jsx`, `Preview.jsx`, `GoalFields.jsx`,
`useCreateTracker.js` and `useTrackerSettings.js`, all 12's); the
§3.1 and §8.1 rows above carry the same rule for the 05 readers this spec
does call. 14's and 12's "nothing to change" notes for §2.8 hold.
00's request that §1.2 carry `RouteHints.addCheckpoint` was already met
by the §1.2 and §1.3 reconcile rows (the mover, the seed's shape, the
received link, the settings view's once-only take); the §1.2 row above
only names the received link where the seed is. 05's request that
`HomeModel.rowReading` and `trackerSubtitle` take `now:`, `cal:` and
`locale:` was already met by the §3.1 row.

### For 00 and the README

*00 §4.1 (files).* No new file in this spec's app target: the library
sheet's views and view model are 14's
(`Tracker/Screens/Tracker/Library/`, 14 §3.1). Rows that change:

- `Util/Shell/OverlayQueue.swift` (TrackerKit, existing): `.library`,
  `needsAccount` six kinds (`compose`, `log`, `report`, `import`,
  `accounts`, `library`); suite `OverlayQueueTests` gains the library
  payload and the sorted list (check-shell L602, L606 to L609).
- `Tracker/App/Overlays/OverlayHost.swift`: presents `.library` (14's
  `LibrarySheet`).
- `Tracker/App/Effects/GoalWatcher.swift`: the checkpoint toast and its
  retraction (§2.11); its pure parts are 04's `Completions`.

*00 §7 and C-186.* C-186's "Applies to" should name 14 and the library
sheet with the import sheet: 14's `LibrarySheetViewModel` (14 §2.11,
§3.10) claims no overlay either, and §2.8 drops the web's
`useLibrarySheet` busy claim on C-186's ground (an App Store update never
reloads a running app). An amendment of C-186, not a new ruling.

*00 §7 name table.* This spec's §3.5 and §16 use the right-hand name,
`OneTap.action(for:entries:running:now:cal:)`; 00's table keeps no 11
row for it (checked), and 05 §3.1's file table names the same signature.

*README.* None: no build-plan item changes. The screens' parts land with
the items that already carry them (Home, the check-in, the shell), after
04's `GoalPace` (K2.2's wave 3) and `Completions` (K2.4a) and 14's
library sheet (A5.10a).

*00 §3.14 (reconcile).* The paragraph on Books, Films and the pace's
checkpoints names the mover that sets `RouteHints.addCheckpoint`, the
seed's shape and the once-only take, and its `RouteHints` comment cites
11 §1.2 beside 12 §10.1 (checked). It cites 11 §1.2 for a received
`…/edit/goal?add=checkpoint`, which this spec carries in §1.3 (§1.2
points there): that citation can read `11 §1.2, §1.3`.

*No new ruling and no new owner question.* I-48's privacy half and I-74
and I-75 stand as written (§10.3).

### Merge (2026-12-18: main d56a583, #179's GPX scanner)

Main moved from `7ad3c23` to `d56a583` with #179: `routeParse.js`'s GPX
tokenizer became a linear scanner (with a TEST-ONLY `gpxTokensForTest`),
`check-routes.mjs` gained two groups, and `data-map.md` §4.10's routes row
names the new export; 09 alone cites those parts (00's Web baseline). None
of this spec's web files changed, so nothing in it changes but the front
matter, which now names main (`git diff 7ad3c23e d56a5833`).

## Update log (2026-12-25: as built)

Built (README A4.3, A4.4, A5.1 to A5.5, A5.16, A5.17, K2.9). Corrected in place: §1.1,
§2.1, §2.3, §2.8, §2.16, §8, §8.3, §11.1. The rest, where this spec and the
files differ:

| Section | As built |
|---|---|
| §2.2 | a profile-form key is decoded before its record is looked for; an empty part of an address under a splat is not found; `RecordUriState`'s pure half is TrackerKit's `RecordUriRule` |
| §2.3 | the four glyphs are outlined, filled only for the place you're in; the sidebar shows at a regular width with a regular height, so a large iPhone on its side keeps the tab bar |
| §2.6 | `SyncWords`' `pending` has no default: the web's rows that leave it out mean 0 |
| §2.7 | the clock is drawn by a `TimelineView` over the store's clock, not `Text(timerInterval:)`, so the previews' fixed time holds; the strip is in the bar on a phone's side |
| §2.8 | the pages open in each place, not the flows or the sheets, are kept when the app leaves the screen and opened again if the system ended it, for that account only (`KeptPlaces`, in `UserDefaults`; not `@SceneStorage`, which an iPad may hand back empty) |
| §2.8 | the host sets the heights; the corners, the grabber and an iPad's size are `SheetScaffold`'s |
| §2.9 | the composer's and first run's state is in TrackerKit; a mention by DID alone reads by its short DID |
| §2.10 | a state toast's view watches `StateToastKeeper.isGone`, never `isUp`: SwiftUI drops an `onChange` whose value changes twice in a frame, and a prompt whose state ended in the frame it came in stayed for good |
| §2.11 | with no preferences record haptics go back to on; the outbox, reminders, badge and widgets share one pending background request (C-44) |
| §2.12 | the keys are scene commands, one owner a key, so holding Command lists them |
| §2.15 | a public challenge opened cold has no bar on an iPad, as the web's |
| §4 | on a phone's side a card's question is beside its answer (I-129) |
| §6, §7.1 | rows can be dragged as well as moved by their buttons; `CheckinQuestion` is in TrackerIntelligence (22) |
| §8.2 | an amount to add starts at what is left of the goal for today only, at the last one logged for another day; a form with a yes/no column can be saved untouched |
| §9 | first run's bar is `FirstRunBarLayout`; the mark beside the app's name is decorative, the name is read |
| §2.3 | a page narrower than the window (a phone on its side, Notifications' 680) has its title over its rows, in the same column (`ScreenScaffold`, `PageBody`) |
| §10 | `LandingModel.model(now:cal:locale:viewer:)` |
| §16 | `CheckinSetupDraft` is 04's `CheckinDraft` with `CheckinSetup`; the flow's engine returns a list of `Effect` values |

Small headings are Gabarito (C-245). Opened cold, Create an account and Sign
in say "What is Ethogram?" where the web says Back.

## Update log (2026-12-26: the web's faults, mended in both)

`../web-faults.md` §2 has each. Here: §3.8 (the days left, counted as Groups counts them), §2.1's `.area` shape, §8's midnight, §8.1's words
for Books and Films, and the refusal's (05 §2.6). In the check-in: a day's
note stays when a card logs the day again (C-257), a check-in answered twice
is merged on the host's copy (I-122, 02 §2.19), and one answered before the
first load undoes nothing another device changed.

## Update log (2026-12-26: Delete account)

00 I-110 settled, C-258; `docs/design/account-deletion.md` §3 and §8. Here: two
phases of the gate (§2.1), Forget's second press and the row `Deleting isn’t
finished` (§11.1, §11.3). Before the gate, `AuthSession.finishClearing` takes
up a clearing of this device that was cut short.

## Update log (2026-12-26: the web's last round)

`../web-faults.md` §2. Here: the words for a figure that can't be read and for
a match with their score alone (§4.5, §8.2, §8.4), a check-in's post composed
for others (`viewer.forOthers`, American English: §5, 00 C-274), the landing's
figures in the reader's signs (§10), and Edit in Accounts, where a press just
after a row went answers nothing (§11.3, 00 C-275).

## Update log (2026-12-28: your Bluesky follows and blocks)

`27-bluesky-graph.md` §4.1 is the spec (00 C-284). Here, §9.2: the profile step
offers them between the profile and the invite, and §9.4: Finish writes the
choice after the profile and before the trackers. Written without Xcode, and run
in it the same day.

## Update log (2026-12-29: buttons that look like buttons)

§11.1, §11.3, §9.2. `Forget` and `Sign out` in Edit, and `Remove` beside a picked picture,
were bare words; they are filled, as on the web. While editing, Welcome back shows an
account's handle alone, so its row keeps its height.

## Update log (2026-12-31: what a check-in earned)

Web D-46, P21.4. §5: the summary's XP line, under the streak. §2.11: what was reached is
written down by 02's `ReachedRecorder`, not by the watcher.

## Update log (2027-01-01: what the web had and the app didn't)

Carried in (00 §7, C-311 to C-316): accepting the terms (§2.1, §2.19), the splash (§2.1a),
trackers suggested from your other apps and a private space in first run (§9.1, §9.3,
§9.4), the landing's second line and What else it does, with How your data works as rows
(§10.1, §10.1b, §10.2), and a toast pushed away (§2.10). The app's own: Log in your own
words (§8.1a). `Coming soon to iPhone and iPad` stays the web's (C-303).
