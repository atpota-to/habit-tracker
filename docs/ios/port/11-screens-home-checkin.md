# 11 · Port spec: the app shell, Home, the check-in and the flows around it

Scope of this file (the "home-checkin" slice of the native port):

| Web source | What it is | iOS home |
|---|---|---|
| `src/app/*` | root, gate, routes, shell, flow layout, the public pages' layout and bar (signed out), nav, overlays, keyboard, theme, sync status, running clock, boot screen and its per-place shapes, Bluesky composer, overlay host, route errors | `ios/Tracker/App/` |
| `src/app/effects/*` | toasts, preference sync, level / goal / double-stop watchers, celebration, sign-in and load-error prompts, boot | `ios/Tracker/App/Effects/` |
| `src/screens/home` | Home (D1, D1b, DD1) | `ios/Tracker/Screens/Home/` |
| `src/screens/checkin` | the check-in flow and its summary (D2, D2b, D2c, D3, DD2) | `ios/Tracker/Screens/Checkin/` |
| `src/screens/checkins` | check-in list, one check-in's setup, reminders | `ios/Tracker/Screens/Checkins/` |
| `src/screens/log` | the log sheet (D4b) and the journal composer | `ios/Tracker/Screens/Log/` |
| `src/screens/onboarding` | first run (D0a, D0b) | `ios/Tracker/Screens/Onboarding/` |
| `src/screens/landing` | signed-out landing (a board since P7.5) | `ios/Tracker/Screens/Landing/` |
| `src/screens/auth` | sign in, create an account | `ios/Tracker/Screens/Auth/` |
| `src/screens/notfound`, `src/screens/shared` | not found; the tracker glyph | `ios/Tracker/Screens/Shared/` |
| hooks used by these | `useHomeModel`, `useNextCheckin`, `useCheckinFlow`, `useCheckinSetup`, `useReminders`, `useOneTap`, `useTrackerClock`, `useLogSheetBusy`, `useMinute`, `useAuth`, `useAppUpdater`, `useBoot`, `useStateToast`, `useHomeFriends`, `useFriendsAppView`, `useJoinedChallenge` (Home's rail and the summary; `useHomeChallenges` now serves only Friends' groups strip), `useChallengeBoard`, `useLoadRetry`, `useSignedOut`, `useRemindersLive`, `usePublicBack`, `useChallengeRecord`, `useBskyCompose`, `useProfileDraft`, `useReferralInvite`, `useImageDrafts`, `useJournalPhotos`, `useActorSearch`, `useAvatarUrl`, `useLeveling`, `useRecordUri`, … (`useNumberEntry` and `useArmedClock` exist in `src/hooks/` but nothing in the app imports them: dead code, no port needed) | view models in the app target; the pure logic in TrackerKit (§16) |

Read with: `docs/design/spec.md` (binding), `architecture.md`, `data-map.md`
(§2.2 logging calls, §2.7 check-ins, §2.8 clock, §5 gate and effects, §5.7
the signed-out public pages, §6.1–6.4, §6.13–6.15), `decisions.md` (D-1,
D-2, D-11, D-15, D-17, D-19, D-21, D-22 matter most
here), `src/ui/README.md` (the primitives these screens are built from; the
DesignSystem port spec covers them) and the artboards D0a, D0b, D1, D1b, D2,
D2b, D2c, D3, D4b, DD1, DD2 in `docs/design/artboards/png/`.

Conventions in this file:

- **Strings in `code font` or “quotes” are normative copy.** Keep the curly
  apostrophe `’` where the web has it. No em dashes, no exclamation marks
  (spec §7). `{name}` marks an interpolation. Every `[App name]` below is
  `AppWords.name` (01 §4.17; the web's `APP_NAME`, 00 §8 I-2), never the
  bundle display name.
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
    PhoneShell.swift            TabView (4 tabs) + running-clock accessory
    PadShell.swift              NavigationSplitView: custom sidebar + detail stacks
    AppSidebar.swift            brand · 4 places · New tracker · next check-in · account · sync
    ScreenScaffold.swift        TabRootHeader / SubPageHeader (port of Screen.jsx Page/ScreenHeader)
    FocusScreen.swift           flow container + FocusBar (port of FocusLayout.jsx)
    SyncStatusView.swift
    RunningClockStrip.swift
    BootView.swift              + BootPlaces.swift (each place's loading shape, §2.1)
    PublicShell.swift           + PublicBar.swift (a public page signed out, §2.15)
    LoadRetry.swift             Try again on a screen's own failed-load card (§2.10; port of useLoadRetry)
    ScreenErrorView.swift       "Something went wrong" (§2.14)
    Overlays/
      OverlayCenter.swift       @Observable open/held queue (port of overlays.js)
      OverlayHost.swift         .sheet(item:) for log, compose, report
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
  Screens/
    Home/        HomeView, HomeHeader, HomeEmptyStates, HomeCheckinsSection, CatchUpCard,
                 HomeTodaySections, HomeFriends, HomeChallengeCard, WeekLedgerCard, HomeViewModel
    Checkin/     CheckinFlowView, CheckinNotAskingView, CheckinCardInput (+ one file per kind),
                 WorkoutFormView, CheckinContextColumn, NoteSheet, CheckinSummaryView, CheckinSession
    Checkins/    CheckinsListView, PauseAllSection, CheckinSetupView (+ sections), RemindersSection
    Log/         LogSheet, LogTrackerPicker, LogBodies, JournalBody, JournalPhotos
    Onboarding/  FirstRunView, IdeasStepView, ProfileStepView, SetupStepView, FirstRunModel
    Landing/     LandingView, SampleTile, DataLevelsView
    Auth/        AuthFrame, BrandMark, SignInView, CreateAccountView, HandleField
    Shared/      TrackerGlyph, NotFoundView; beside them 12 §7.10's MissingRecordView,
                 LoadNoticeView, TryAgainButton, MadeToasts (owner 12)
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
  `.challenge(uri:)`, `.notifications`, `.achievements`, `.leaderboard`,
  `.settings`, `.notFound(path:)`. Other files add their own.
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
  `openTrackerSettings(uri, section:)`, `openProfile(did, tab:, hint:)`,
  `openActivity(…)`, `openChallenge(uri)`, `openNotifications()`,
  `openAchievements()`, `openLeaderboard()`, `openSettings()`,
  `openSpaces()`, `openInvites()`, `openEditProfile()`,
  `openBlockedAccounts()`, `goBack(fallback:)`, plus `openNewChallenge()`
  (`/friends/groups/new`), `openNewGroup()` (`/friends/groups/new-group`),
  `openTrackerHistory(uri)` (`…/history`) and the legacy aliases the web
  keeps (`openDetail` = `openTracker`, `openHistory` = `openTrackerHistory`,
  `openChallengeDetail` = `openChallenge`, `openUserProfile(did, actor, tab)`
  = `openProfile(did, tab:, hint: actor)`, `closeSheet` = `goBack`).
  `openCheckinDone` replaces by default (`replace: true`); `openProfile`'s
  `hint` (`{ handle, displayName, avatar }`) and `openActivity`'s `item` ride
  along so the header paints at once. Every mover returns `false` before the
  router exists (web `go()`), so a store callback at launch is a no-op. A
  mover sets the tab that
  `tabForPath` (TrackerKit) names for the destination, then appends to that
  tab's path, so an opened tracker lands under Trackers and someone else's
  profile under Friends.
- **The back rule** (nav.js): back pops when the app pushed the page; a page
  opened cold from a link replaces itself with its parent. Natively: a deep
  link builds the full stack (`[parent, page]`), so the system back button
  always leads into the app, never out. No custom back links: use the
  system navigation bar's back button, whose title is the parent's title
  ("You", "Check-ins", "Trackers"), which matches the web's "‹ You". (The
  web marks the parent a cold Back puts in place as still the visit's first
  page, `isPushed`/`FIRST_OF_VISIT` in `nav.js`, so its own Back follows the
  same rule; a native stack built from the link already does this.) Signed
  out, a public page's way back is §2.15's.

### 1.3 Deep links and universal links

`TrackerApp.onOpenURL` and `.onContinueUserActivity(NSUserActivityTypeBrowsingWeb)`
parse with TrackerKit `RouteParser` (port of `nav.js#recordTarget`,
`tabForPath`, `utils/permalinks.js#parseRecordRoute`). Every web route in §2.2
resolves; `?ref=` is captured first (TrackerKit `ReferralService.captureRef`),
before the session check, exactly as `main.jsx` does, except for a URL on
the OAuth callback's path, which is dropped before any parsing (below). A notification tap
(reminder) carries `/check-in/{id}` in `userInfo["path"]` and goes through the
same parser. Unknown paths open `NotFoundView` (§12). Signed out, the parsed
address goes through `signedOutView` (§2.1) instead: the landing, Create an
account, a public page (§2.15) or the sign-in at that address.

**No URL signs anyone in (00 §7 C-15, 03 §2.5; the web's sign-in nonce).**
A sign-in completes only from the URL that the `ASWebAuthenticationSession`
the app itself started for that sign-in hands back, once. Nothing on this
path (`onOpenURL`, `onContinueUserActivity`, a universal link once I-7 adds
them, a notification, a widget, control or intent URL) ever reaches
`AuthModel`'s completion, and `TrackerApp.onOpenURL` never completes a
sign-in: a URL shaped like the OAuth callback (`AppConfig.oauthCallbackURL`'s
`oauth/callback` path, `…?session=…&did=…`) arriving here is dropped unread,
never parsed for `session` or `did`, never stored or logged; `RouteParser`
discards that path before any other parsing (00 §7 C-41, 23 §6.9) and
removes `session`, `did`, `signin`, `error` and `error_description` (the
web's `CALLBACK_PARAMS` and `CALLBACK_EXTRA_PARAMS`) from any other address
before routing it. The app registers no
`CFBundleURLTypes` for the callback scheme. This closes the hole the web
closed in P6.19: a link carrying someone's `?session=&did=` signed its
visitor into that account.

---

## 2. The app shell (`src/app`)

### 2.1 The gate (`AppRoot.jsx`, `gate.js`, `BootScreen.jsx`)

TrackerKit `GatePhase.of(auth:, store:, sync:, onboardingOpen:)` is a straight
port of `gate.js#gatePhase` and `awaitingFirstLoad`:

```
if !auth.isReady                                  → .booting
if !auth.isAuthenticated                          → .signedOut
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
4. The phase view. While booting, `offline = auth.isReady && sync.online ==
   false`, and the address is the one the app was opened on (a reminder, a
   widget, Siri, a deep link), else `/`:

| Phase | View |
|---|---|
| `.booting`, the address is a flow (`RouteParser.flowOf`: `checkin`, `summary`, `form`) and `GatePhase.flowBootShape` is `.flow` (not offline, and auth ready or `hadSession()`) | that flow's boot, presented as its cover (`FocusScreen`, never inside the tabs): the check-in's dark page with the FocusBar and the card's place (on a phone the card's own size and place); the summary's light column with `Done` at the foot; a form (New tracker, a new challenge or group) the light FocusBar over a title and rows. The way out already works: Leave / Cancel goes back, else to the flow's parent (Home; Trackers for New tracker; Groups for the other forms); the summary's Done (and Esc) goes Home |
| `.booting`, a flow address, `flowBootShape` `.neutral` (nobody known on this device yet: the sign-in may be next) | a plain `BootView(shape: .neutral)` |
| `.booting`, `GatePhase.bootChrome` is `.shell` | the shell (`PhoneShell`/`PadShell`) with `BootView()` in the address's place, in that place's shape, tabs inert |
| `.booting`, otherwise (`.bare`) | bare `BootView(offline:)` (bare, so the tabs never flash before first run) |
| `.signedOut` | by `GatePhase.signedOutView(path)`: `/` → a `NavigationStack` rooted at `LandingView`; `/create-account` → `CreateAccountView`; a public page → `PublicShell` (§2.15) drawing that screen read only; any other address (`/sign-in` and every deep link) → `SignInView`, which returns there after sign-in |
| `.onboarding` | `FirstRunView()` as the whole window (it is not a sheet; it replaces the shell) |
| `.ready` | `PhoneShell` (compact) or `PadShell` (regular) |

`GatePhase.bootChrome(auth:, store:, offline:, hadSession:)` (port of
`gate.js#bootChrome`): auth not ready → `.shell` when this device had a
session (`hadSession()`, a UserDefaults flag), else `.bare`; offline →
`.bare`; else `.shell` once the store holds a preferences record with
`onboardedAt` (the load publishes that one read the moment it lands, before
the rest, while there is no snapshot: 02 §2.5), since first run then never
opens, and `.bare` until then and for an account that looks new.
`flowBootShape(auth:, isFlow:, offline:, hadSession:)`: not a flow, or
offline → nil; else `.flow` when auth is ready or the device had a session,
else `.neutral`. Verified (node, `origin/main`): `bootChrome` → `shell`
(not ready, had a session), `bare` (not ready, none), `bare` (offline),
`shell` (`onboardedAt` set), `bare` (no preferences); `flowBootShape` →
`neutral`, `flow`, nil offline, nil for a non-flow.

`BootView` (port of `BootScreen.jsx` and `BootPlaces.jsx`):

- **The address's shape** (`BootView.shape(for:)`, port of `shapeOf`): one of
  the four places, or the board (`/trackers/board`); a flow's (`checkin`,
  `summary`, `form`, above); someone's profile and its views `profile` (its
  followers and following lists are `sub`); a tracker's permalink (not its
  `/history`) and a challenge `record`; anything else `sub`. Each is the
  page's own layout with placeholder blocks where its data goes, so little
  moves when the account lands: **home** the head with Log and the bell, the
  hero as the ink card it will be (its blocks in the chip tone), then on a
  phone a section of rows, on iPad the wide hero, the week's ledger card and
  the rail's friends card; **trackers** List | Board, the count and grouping,
  sections of tracker rows with their one-tap buttons; **board** the
  switch on Board, the selects and a section of tiles; **friends** Following
  | All | Discover, the groups strip and two feed cards (on iPad the rail's
  card beside them); **you** the head, the level card, the badges row and the
  settings rows; **profile** the back row, the head, Follow and Share, the
  tabs and the tiles; **record** the tracker's or challenge's band in neutral
  tones over its panel; **sub** the back row, a title and a panel of rows in
  the 680 pt column. Build each from the screen's own views over a
  placeholder model under `.redacted(reason: .placeholder)` (a shimmer that
  stops under Reduce Motion). A title that needs no data is drawn as itself
  (`.unredacted()`) and is the page's heading: Home's date and greeting,
  `Trackers`, `Friends`; elsewhere the heading is the status words, hidden.
- The loading block is one element: `.accessibilityElement(children:
  .ignore)` labelled `Loading your trackers` (the default label), and post
  `AccessibilityNotification.Announcement` of it once after appearing.
- `shape: .neutral`: a plain page with the hidden heading and the loading
  element, nothing else.
- `offline: true`: title `You’re offline`, text `Your trackers load as soon
  as you’re back online.`, and the sync pill only while changes wait to
  sync (the title already says offline); announced as `You’re offline. Your
  trackers load as soon as you’re back online.` The reconnect resync loads
  the account and the gate moves on by itself.
- The web's other boot shapes exist only while a screen's code loads (first
  run's chips; the landing, sign-in and Create an account as `neutral`; the
  route `ScreenFallback`). Swift views don't lazy-load: drop them.

Launch: a plain `LaunchScreen` in `--page` colour (white / `#131218`), no
logo animation, so the boot view that follows it shows no change of colour.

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
| `/profile/edit` (any case, percent-decoded: `/profile/Edit` and `/profile/%45dit` too) | EditProfile | You tab (other file) |
| `/profile/:actor`, `/profile/:actor/:tab` | Profile | Friends tab, or You when `:actor` is you (`isMe` by DID or handle) |
| `/profile/:actor/:nsid/:rkey[/…]` and `/space/:authority/:type/:skey/:did/:nsid/:rkey[/…]` | RecordRoute | `RouteParser.recordTarget`: a tracker → `.tracker(uri, suffix: nil/history/log)`; `…/edit[/:section]` → `.trackerSettings`; a challenge → `.challenge`; an entry → `.activity`; a folder → Trackers grouped by folder; anything else → `.notFound`. `…/log` opens the tracker page **and** the log sheet over it. |
| `/settings`, `/settings/blocked`, `/settings/spaces`, `/settings/invites`, `/notifications`, `/achievements`, `/leaderboard` | You's sub-pages | You tab (other file) |
| `/feed`, `/feed/*` | redirect | Friends |
| `/challenges`, `/challenges/*` | redirect | Friends › Groups |
| `/challenges/new` | redirect | new challenge cover |
| `/insights`, `/insights/*` | redirect | Trackers › Board |
| `/folder/*` | redirect | Trackers |
| `/log`, `/log/*`, `/quick-log`, `/quick-log/*`, `/record` | redirect | Home |
| `/sign-in`, `/create-account` while signed in | redirect | Home |
| anything else | NotFound | `.notFound(path)` |

`tabForPath(path, me:)` (TrackerKit, exact port) decides the tab for a deep
link and the sidebar's current item: `/` home; `/trackers…` trackers except
`/trackers/new…` (a flow, nil); `/check-in…` nil; `/friends`, `/challenge`,
`/activity` friends; `/check-ins`, `/settings`, `/notifications`,
`/achievements`, `/leaderboard` you; `/space/…` friends for a challenge or
entry, else trackers when it is yours (or when no DID is known, or the path
doesn't parse), friends when another member's;
`/profile` and `/profile/edit` you; `/profile/:actor` and
`/profile/:actor/:tab` you when it is you (`isMe`: the DID, or the handle
compared lower-cased with a leading `@` stripped), else friends; a tracker or
folder under `/profile/:actor/…` trackers when yours or when no DID is known,
else friends; a challenge or entry friends; any other collection nil; an
unknown first segment nil. Leading and trailing slashes are stripped first
(`/trackers/` = `/trackers`). Verified vectors (node, me = `did:plc:me` /
`me.test`): `/` home · `/trackers/new/x` nil · `/check-in/ev` nil ·
`/check-ins/x` you · `/profile/@ME.test` you · `/profile/other.test` friends ·
`/profile/me.test/to.atpota.tracker.number/abc` trackers · the same under
`other.test` friends · `/zzz` nil · `/profile/%E0%A4%A` (an actor that
doesn't decode, someone's profile that can't be found) friends ·
`/profile/Edit` and `/profile/%45dit` you (your editor). The router matches
`/profile/edit` the way `Permalinks.isFlowPath` does (06): each segment is
decoded with a decode that fails rather than throws, and an actor that
decodes to `edit` in any case is your editor, never someone's profile. A
malformed escape is no record (`recordTarget` nil, `.notFound` for a record
path, Friends for `tabForPath`) and never crashes.
`recordTarget` vectors: `…/number/abc` → tracker (suffix nil) ·
`…/abc/history` · `…/abc/log` → tracker with that suffix · `…/abc/edit/goal`
→ settings, section `goal` · `…/abc/zzz` → not found · a folder → redirect
`/trackers?group=folder` · `…/entry/abc` → activity · `…/challenge/abc/x` (a
suffix on a challenge) → not found.

`RouteParser.flowOf(path)` (port of `nav.js#flowOf`): `/check-in/{id}` →
`checkin`; `/check-in/{id}/done` → `summary`; `/trackers/new` and anything
under it, `/friends/groups/new`, `/friends/groups/new-group` → `form`; else
nil (trailing slashes ignored). The boot screen takes its shape from it
(§2.1).

`RouteParser.publicPageOf(path)` (port of `nav.js#publicPageOf`, P6.19,
D-22, I-3) names the screen a visitor who isn't signed in reads at an
address, or nil (the sign-in, at that address): `profile` for
`/profile/{actor}` (a DID, encoded or not, or a handle, `@` optional; not
`edit` in any case or escape) and `/profile/{actor}/{tab}` for a tab
`FriendsProfile.profileTab` knows (any case); `tracker` for a tracker's
permalink, plain or `/history`; `challenge` for `/challenge/{did}/{rkey}`
or a challenge's permalink; `activity` for `/activity/{did}/{rkey}` or an
entry's permalink. Nil for `/profile`, `/profile/edit`, a tracker's `/log`
and `/edit[/…]`, a folder, the `/space/…` form (a space read needs a
session), any other lexicon, an unknown tab or suffix, an empty segment
inside the path, a malformed escape in any segment, and every other route.
The query, the hash and a trailing slash don't change the answer. Verified
(node, `origin/main`; `T` = `to.atpota.tracker`): `/profile/alice.test`,
`/profile/@alice.test/followers`, `/profile/alice.test/Badges`,
`/profile/alice.test/?x=1` → profile · `/profile/alice.test/{T}.number/abc`
and `…/abc/history` → tracker · `…/{T}.challenge/abc`,
`/challenge/did%3Aplc%3Aa/r1` → challenge · `…/{T}.entry/abc`,
`/activity/did:plc:a/r1` → activity · nil for `/profile`, `/profile/edit`,
`/profile/EDIT`, `/profile/%45dit`, `/profile/alice.test/zzz`, `…/abc/log`,
`…/abc/edit`, `…/{T}.folder/abc`, `/activity/x`, `/profile//x`,
`//profile/x`, `/profile/%E0%A4%A`, `/trackers`, `/check-in/ev`, a
`/space/…` tracker. `GatePhase.signedOutView(path)`: `/` → `landing`,
`/create-account` → `createAccount`, a `publicPageOf` hit → `public`, else
`signIn` (`/sign-in` included).

Path builders (`trackerPath`, `checkinPath`, `checkinDonePath`,
`checkinSetupPath`, `profilePath`, `activityPath`, `challengePath`, constants
`HOME_PATH` `/`, `TRACKERS_PATH` `/trackers`, `BOARD_PATH`, `NEW_TRACKER_PATH`
`/trackers/new`, `FRIENDS_PATH`, `GROUPS_PATH`, `YOU_PATH` `/profile`,
`CHECKINS_PATH` `/check-ins`, `SETTINGS_PATH`) are ported to TrackerKit
`Paths` because share links, OG URLs and App Intents need the web form.
Also port `trackerSettingsPath(uri, section)` (`…/edit` or
`…/edit/{section}`), `trackerHistoryPath(uri)`, `NEW_CHALLENGE_PATH`
`/friends/groups/new`, `NEW_GROUP_PATH` `/friends/groups/new-group`,
`SPACES_PATH` `/settings/spaces`, `INVITES_PATH` `/settings/invites`.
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

**Phone (`PhoneShell`)**: a native `TabView(selection: $router.selectedTab)`
with four `Tab`s, each holding a `NavigationStack(path:)`:

| Tab | Title | SF Symbol (outline / filled when selected) | Root |
|---|---|---|---|
| `.home` | `Home` | the DesignSystem nav icon (house) | `HomeView` |
| `.trackers` | `Trackers` | grid | `TrackersView` (other file) |
| `.friends` | `Friends` | people | `FriendsView` (other file) |
| `.you` | `You` | person | `YouView` (other file) |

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

**iPad (`PadShell`)**: `NavigationSplitView(columnVisibility:)` with
`AppSidebar` as the sidebar column (232 pt ideal width, `.navigationSplitViewColumnWidth(min: 220, ideal: 232, max: 260)`)
and the selected place's `NavigationStack` as the detail. Do not use
`.sidebarAdaptable`: the sidebar must carry New tracker, the dark next-check-in
button and the account, which a tab sidebar can't.

`AppSidebar` top to bottom (port of `ui/shell/Sidebar.jsx` as the shell fills it):

1. Brand: the mark and `[App name]` (D-14 placeholder; the one constant
   `AppWords.name`), decorative (`.accessibilityHidden(true)`).
2. The four places as 44 pt rows, current one on `--fill-on` with
   `.isSelected`; the You row shows the unread badge as a trailing count.
   Group them with `.accessibilityElement(children: .contain)` labelled
   `Main`.
3. **New tracker** outline button (plus icon), trailing key hint `N` when
   shortcuts are on (`Kbd`, `.accessibilityHidden(true)`); opens the New
   tracker cover. Hardware: N (§2.12).
4. **Next check-in** (only on pages other than Home, and only when
   `nextCheckinSummary` is non-nil, and not while booting): the
   `--checkin-sidebar` button (light: the dark `--checkin` #17161D with
   `Start` as plain white words, `--checkin-sidebar-go` transparent; dark:
   the `--checkin-chip` grey with `Start` as the hero's white
   `--checkin-on` button) under the check-in's name (`Evening check-in`,
   hidden from VoiceOver), its text (`6 to go`, `Next at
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
`dueSoon` (`HomeModel.dueSoon`, 05: a set time later today within
`SOON_MINUTES`, 60, reads as due; a random moment never does), `Next at
{HH:MM}` with a valid time, `Not yet` without; `One is waiting` when
waiting. Name `{checkin.name or "Your"} check-in`. Home's hero asks the same
`dueSoon`, so at 20:20 for a 20:30 check-in both read `6 to go` (the web
fixed the p618 divergence this way).

Shell shortcuts: N → New tracker, / → focus the current screen's search
field (screens register one through a `SearchFocus` environment action),
both disabled while booting (§2.12).

Focus after a route change (`useRouteFocus`): native pushes already move
VoiceOver focus to the new screen; for the check-in's card changes use
`@AccessibilityFocusState` (§4.8). Drop `SkipLink`.

### 2.4 Screen chrome (`Screen.jsx`)

Every web screen is one `<main>` with one `h1`. Natively:

- **Tab roots** (Home, Trackers, Friends, You) draw their own header
  (`TabRootHeader`): optional kicker line (`--fs-secondary` 14/20,
  semibold, `--dim`), the title (Gabarito 800, 34/40 pt phone, 42/48 pt iPad
  (`--fs-title` / `--fs-title-xl`), tight tracking, `.accessibilityAddTraits(.isHeader)`),
  up to two trailing 44 pt round actions. Use `.toolbar(.hidden, for:
  .navigationBar)` on the root and keep `.navigationTitle(title)` for the
  back-button title of pushed pages. Under the title on phone, the sync pill
  on its own line (zero height while synced).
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
     `surface: .light` on iPad is a 64 pt surface bar with a hairline.
2. A centred `SyncStatusView(layout: .phone, surface: .checkin?)` line under
   the bar (nothing while synced): flows are where most writes happen.
3. The body column: phone gutter; on iPad a 680 pt readable column centred
   (the check-in widens it, §4.3).

`surface: .checkin` paints `--checkin-page` (#17161D in the light theme;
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
| private changes held: online (`connectionOf == .online`), nothing syncing and nothing queued | `SyncStatus.heldLine` (02 §3.8, the port of `syncStore#heldWords(held, heldWhy)`, passed the counts by reason explicitly, so the words never fall back to a default) |
| synced | nothing is drawn |

Precedence is the table's order: offline beats unreachable beats syncing
beats queued (`online:true, unreachable:true, syncing:true, pending:3` →
`Can’t reach the server · 3 changes to sync`); `1 change` / `n changes`
(verified with node). The held words take the place of the online words
only when nothing else is going on: offline or the server out of reach says
that first, and a flush or a queue says its own words until it settles.

**The held words** (writes into a space that the outbox keeps but this
session can't save; they are not `pending`, which syncs by itself): one
sentence per reason, in this order, `{n}` the count and the first form for
one (02 §1.17 owns the counting):

- a new sign-in can release them (`not-granted`, `scope`, `caps`, and any
  count no reason accounts for): `1 private change is waiting. Sign in
  again to save it.` / `{n} private changes are waiting. Sign in again to
  save them.`
- `env-off`: `1 private change is waiting: this app’s server hasn’t turned
  private spaces on.` / `{n} private changes are waiting: this app’s server
  hasn’t turned private spaces on.`
- `refused`: `… is waiting: your account’s sign-in server doesn’t allow
  private spaces yet.` / `… are waiting: …`
- `pds`: `… is waiting: your account’s server doesn’t offer private spaces
  yet.` / `… are waiting: …`
- `unsupported`: `1 private change is waiting: the server it’s kept on
  can’t take it yet.` / `{n} private changes are waiting: the server
  they’re kept on can’t take them yet.`
- `unreachable`: `1 private change is waiting: its server isn’t
  answering.` / `{n} private changes are waiting: their server isn’t
  answering.`
- a reason this build doesn't know: `1 private change is waiting to be
  saved.` / `{n} private changes are waiting to be saved.`
- `closed` (their group is closed to you): `1 change can’t be saved: its
  group isn’t open to you.` / `{n} changes can’t be saved: their groups
  aren’t open to you.`

They are joined by a space, so a mix reads as two or three sentences. Held
changes last (until a new sign-in, a group opening again, a server
answering), so on a phone they are drawn at once, not after `waited`
(`held` is not busy: only `pending` and `syncing` start or keep the 3 s
wait, `syncStore.js#setSync`, 02 §1.17); `SyncStatusView` reads
`SyncStatus.held`, `heldWhy` and `heldLine`, and `heldClosed` is the
`closed` part of `held`; the pill is marked held so its words may wrap onto more lines (file 10 §9.6's
held pill), never cut short.

**When the words draw** (`SyncWords.shown(online:, unreachable:, waited:)`,
port of `syncWords.js#syncShown`): where the pill takes a line of the page
(a phone's title row or sub-page toolbar, a flow's line under its bar, first
run's top row) only what lasts draws at once: offline and the server
unreachable. The online words (`Syncing`, `3 changes to sync`) draw only
once `SyncStatus.waited` is true (changes, or a flush, have waited
`SyncStatus.waitDelay`, 3 s, without a break; 02 §1.17), so a write that
lands in a moment never moves the page under the finger or VoiceOver focus.
The iPad sidebar's words draw at once. **Signed out nothing is drawn or
announced**, wherever a screen places the pill: its words and the connection
announcements below are about your changes, and a visitor has none (the
web's `SyncStatus` returns nothing signed out, its hidden status line
included). `SyncStatus.online` itself stays live signed in or out, since a
public page's own offline words read it (below).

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
`AuthModel.offline`. The app's `NetworkMonitor` always calls
`sync.set(online:)` first, signed in or out, then
`store.connectivityChanged(online:)`, which refreshes only with an account
bound (02 §3.9), so a signed-out page's offline words clear on reconnect.

### 2.7 The running clock strip (`RunningClock.jsx`)

Shows the one running clock (`store.runningTimer`, the PDS singleton) on
every screen **of the shell** except its own tracker's page (which draws the
same clock with its own Stop). The web hides it only on the tracker's plain
page path (`trackerPath(uri)`, trailing slashes ignored), so the tracker's
`/history` and `/edit` sub-pages still show it. It is never drawn in a flow
(the check-in, its summary, New tracker, first run: FocusLayout has no strip;
the time card shows the clock itself), nor while booting; natively the
covers hide the tab accessory anyway.

```
● Reading · Fiction ⌄                    42:00   ■ Stop
```

- Where: phone → `.tabViewBottomAccessory` (above the tab bar); on a page
  that hides the tab bar → a `safeAreaInset(edge: .top)` band under the
  status bar; iPad → a sticky band at the top of the detail column
  (`safeAreaInset(edge: .top)` on the detail `NavigationStack`).
- Content: the band is the tracker's tint (`--l-tint`) with `--l-ink-deep`
  text; a 10 pt pulsing `--l-solid` dot (pulse off under Reduce Motion,
  decorative); the tracker's **name** as a button that opens its page
  (`openTracker(uri)`); when the tracker has categories, ` · ` then a compact
  `Menu`/`Picker` of the categories (`categoryChoices(cats, current)`),
  accessibility label `Category of the running {name} session`, changing it
  calls `setClockCategory(c ?? nil)`; with no categories but a stored
  category, ` · {category}` as text. A clock whose tracker's group is closed
  to you (`SpacesView.closedLockOf(tracker)` non-nil) only reads, as its
  page does: no picker, the stored category as words (a change there
  couldn't be saved); Stop still works, and the session stays on this
  device; the elapsed time `42:00` / `1:06:12`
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
- **Native addition (recommended):** start a Live Activity
  (`RunningClockActivity`, ActivityKit) whenever `runningTimer` becomes
  non-nil, with the same name, category and a `Text(timerInterval:)`; its
  Stop button is an `AppIntent` (`StopClockIntent`) running the same
  `stopClockWithToast`. End it when the clock stops on any device (the next
  `load()` clears it). Owned jointly with the App Intents file.

### 2.8 Overlays (`overlays.js`, `OverlayHost.jsx`)

`OverlayCenter` (`@MainActor @Observable`, app target; the pure hold rule is
TrackerKit `OverlayQueue.holdsCompose(route:, openCount:)`):

- `open: [Overlay]`, `held: [Overlay]`, where `Overlay = { id, kind: .compose
  | .log | .report, payload, busy }`.
- `openLogSheet(trackerUri: String? = nil, date: String? = nil, rkey: String?
  = nil, edit: Bool = false)` → kind `.log`. (On the web `openLogSheet` takes
  only `trackerUri` and `date`; History's Edit calls `openOverlay('log', {
  trackerUri, date, rkey, edit: true })` directly. The native signature merges
  the two; `LogSheet` reads all four.)
- `openReport(target)` → kind `.report` (moderation file draws it); `target`
  is `{ type: account|tracker|entry|comment|challenge, did, uri?,
  collection?, handle?, name?, trackerName? }`.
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
- `closeAllOverlays()` on sign-out.
- **Signed out** (a public page, §2.15) every kind needs an account (the
  composer posts as you, the log sheet logs, a report is sent as you;
  `NEEDS_ACCOUNT`): one asked for is never drawn and is closed at once (held
  ones are released first, then closed), so it holds nothing else back and
  no stray control can put a sheet over a page that writes nothing.
- Busy flags exist on the web only to defer a PWA reload; there is no
  equivalent on iOS. Keep `setOverlayBusy` as a no-op hook so state
  restoration could use it later; drop the update deferral.

`OverlayHost` presents the topmost open overlay with
`.sheet(item: $center.presented)` (the web draws every open overlay at once,
stacked; one presented sheet at a time is the native equivalent, the rest
wait in `open` order):

- `.log` → `LogSheet` (§8), detents `[.medium, .large]`, starting `.large`
  for a journal/form/session, `.medium` otherwise; on iPad a centred
  form-sheet (`.presentationSizing(.form)` / `.formSheet`, max 520 pt,
  spec §10.4).
- `.compose` → `ComposerSheet` (§2.9), detent `.large`.
- `.report` → `ReportSheet` (moderation file).
- A sheet that fails to load data (offline before its tracker exists) closes
  and toasts: offline `That needs a connection the first time. Try again
  when you’re back online.`, else `Couldn’t open that. Try again.` (error,
  5 s). (On iOS there are no chunks to miss; keep the copy for a model that
  throws when building.)
- Sheet anatomy (spec §4.1): grabber (system `.presentationDragIndicator(.visible)`),
  32 pt top corner radius (`.presentationCornerRadius(32)`), title +
  optional description + optional leading icon, the body, the primary in the
  foot (a bottom `safeAreaInset` bar). Scrim `rgba(23,22,29,.45)`: use the
  system dimming. Focus moves into the sheet and back to the opener on close
  (system). Esc closes (system `.cancelAction`).

### 2.9 The Bluesky composer (`Composer.jsx`, `useBskyCompose.js`, `utils/shareCompose.js`)

Opened only through `OverlayCenter` (held during a check-in). Payload:
`{ kind: log|challenge|invite, message, mentions?, embed?, link?, ogImageUrl?,
trackerUri?, firstRun?, subject?, visibility?, omitted?, omittedAll? }`.

Refused before it draws (and closes at once): nothing composable
(`isComposable`), or the payload names a space (`namesSpace`); the second
toasts `ShareCompose.spaceRefusedToast(payload)`: `That’s in {place}, so
it isn’t posted to Bluesky.`, `{place}` by where what it names is
(`payloadPlace`, 06: `a private group` for a group this app made, `a group`
for an Open Social group, `your private space` for your own, both joined by
` or `; a group is never called a space).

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
  is the field's error): `This is in {place}, so it can’t go on Bluesky.`
  (`payloadPlace`, as the toast above) · `Sign in to post to Bluesky.` · `You’re offline. Posting needs
  a connection.` · `Write something to post.` Announce once when it starts to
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

TrackerKit `ToastCenter` (00 §3.12, 02 §3.8; the store pushes into it):
`push(_ message, _ kind: .info|.success|.error = .info, ttl: 3.5 s,
action: ToastAction?, dismissible: true) -> id`, `dismiss(id)`,
`hold(id, held)`, `isShowing(id)`. A nil or zero `ttl` stays (no clock). A
timed toast with an action lives at least `ToastCenter.actionTTL` (8 s), so
there is time to reach it.

`ToastHost`:

- **Holding a toast** (WCAG 2.2.1, `holdToast`): while VoiceOver or
  keyboard focus is inside a toast (`@AccessibilityFocusState` /
  `@FocusState` on it), or on iPad the pointer is over it (`.onHover`),
  call `hold(id, true)`; its clock stops and runs on with what was left
  once both have gone (`hold(id, false)`). None waits for ever. A toast that
  goes with focus inside it (its action or close pressed, or taken down by
  what pushed it) moves focus to the screen's heading first; with a sheet
  open the sheet keeps focus.
- Position: phone, above the tab bar and the clock accessory (bottom, 16 pt
  gutters); while a sheet is open, at the top (the web moves them up so a
  sheet's foot isn't covered); iPad, bottom trailing. Stack newest last.
  **During a check-in** (every state of its page, all on the dark surface,
  §4.2; its summary is a light page and keeps the foot) they sit at the
  top, under the way out, and a
  toast that stays (no close button: signed out, the first load failed)
  pushes the page down; a brief one lays over the card's head for its
  moment (owner, 2026-10-20, spec.md §10.5). Elsewhere a toast that stays
  makes room for itself at the foot, so it never covers the end of a list or
  a sticky Save (WCAG 2.4.11). 10 §9.7 owns both placements and their
  numbers (the offsets, the 280 pt band, the inset).
- The region's accessibility label is `Messages` (the bell and the
  Notifications page already say "Notifications").
- Look: ink text (15 pt / 600) on `--surface`, a 1 pt `--line` ring plus the
  dialog shadow, **16 pt radius** (`--r-field`), min height `--field-h`,
  max width `--dialog-max`. Error: a 1.5 pt `--ink` ring instead of the
  `--line` one, the 20 pt alert icon leading, hidden prefix `Error: ` in the
  accessibility label. **Never red.**
- An action button (one), then a close button (`Dismiss`) unless
  `dismissible == false`. The action runs, then the toast goes (even when
  the action throws).
- Each new toast is announced (`AccessibilityNotification.Announcement`).
  The web's toast region is one polite live region for every type (errors
  included); a native `.high` priority for errors is an addition, not
  parity.
- Haptics: none for toasts (celebrations have their own).

`StateToast(show:, message:, type:, action:)` (port of `useStateToast`):
while `show` holds, exactly one sticky, non-dismissible toast; a changed
message replaces it; it goes when `show` goes; if its action ran and the
state still holds, it comes back. Used by:

- **SignInPrompt** (`auth.isAuthenticated && auth.needsSignIn`; type info):
  online, `You’ve been signed out. Your changes are kept on this device
  until you sign in again.` (reason `expired`, and any unknown reason) or
  `Sign in again so your changes can sync. They are kept on this device
  until then.` (reason `reauth`), action `Sign in` →
  `auth.login(session.handle ?? session.did)`; if that throws, toast the
  error or `Couldn’t start signing in.` (error). Offline (Sign in could only
  fail): `You’ve been signed out. Sign in again once you’re back online.
  Your changes are kept on this device.` with no action; back online, the
  online words and Sign in replace it.
- **LoadErrorPrompt**: shown while `auth.isAuthenticated && !auth.needsSignIn
  && store.status == .error && !store.retrying && !loadErrorCards.shown`,
  and only once that has held for 120 ms (so a screen's own card is seen
  first and the toast never flashes up). Online: `Couldn’t read your
  trackers from your account. Anything you change is kept on this device.`
  (error), action `Try again` → `store.refresh()` (errors swallowed; a
  second failure brings the toast back). Offline: `Your trackers load when
  you’re back online. Anything you change is kept on this device.` (info,
  no action; the reconnect resync loads the account by itself). It stands
  aside while a load runs again (`retrying`), while the session is dead
  (SignInPrompt's toast is the way forward), and while a screen draws its
  own card for the failed load (`LoadErrorCards`, 02 §3.8; one fact, one
  place).

**`LoadRetry`** (app, port of `hooks/useLoadRetry.js`): Try again on a
screen's own failed-load card (Home, the check-in, its summary, the
check-ins list, a check-in's setup, the log sheet's picker; 12 and 13 use it
for theirs). While the card is up it holds a `LoadErrorCards` release
(`.loadErrorCard(active:)`), so the app's toast stands aside and the card
announces itself (`Empty` live). `retry()` runs the store's `refresh()` (or
the screen's own read); the button is busy (`Loading`) while it runs and
while `store.retrying` (Try again pressed elsewhere, or the reconnect and
foreground resyncs), so the card keeps its button and the button keeps
focus. `attempt` counts retries that came back; the card is keyed by
it, so it is announced again. A read that lands takes the card away and
moves focus to the screen's heading (or the screen's first row where it
says so); one that fails again leaves focus on Try again. Offline the card
offers no Try again (it could only fail) and says the trackers load when
you're back online.

### 2.11 App-wide effects (`effects/*`, `useBoot.js`)

`AppEffects` is a view modifier on the root (or an `@MainActor` object
started from `TrackerApp`) that:

- **Boot** (`useBoot`): when authenticated with a DID,
  `store.initTrackers(agent:, did:, handle:)`,
  `NotificationStore.initNotifications(did)`, `SpaceStore.initialize(did:)`
  (02 §3.8; the web's `initSpaces(client, did)`) (all idempotent per DID).
  Nothing waits on the spaces check: the app is complete on the public
  network, and the space surfaces appear only once it comes back supported.
  During an early sign-in (a device signed in before, painted from its
  snapshot while the session is asked, 03) this runs before the session
  answers: the spaces store paints its cache at once, and its probe,
  listings and reads wait for the same answer the tracker store's loads wait
  for (`SpaceStore.hold(until:)`, which `TrackerStore`'s hold passes on).
  Refresh notifications when the app becomes active, at most once a
  minute.
- **Foreground resync** (`useForegroundResync`): on `scenePhase == .active`
  → `store.refresh()` (min interval as the store defines). Also
  `BGAppRefreshTask` to flush the outbox and reschedule reminders (§7.4).
- **PreferencesSync**: when `preferences.value` changes, apply `theme`
  (`system`, `light`, `dark`; anything else is system) through
  `ThemeController` and `haptics` (`!= false`) to `Haptics.enabled`, skipping
  repeats.
- **LevelWatcher**: when `useLeveling` (TrackerKit `LevelingModel`) is
  ready and the level holds for 1.5 s, and a load this session came back
  complete (`loadedAt`): no `claimedLevel` → `markLevelClaimed(level)`
  silently; `level > claimed` → toast `Level {n} · {title}` (info, 8 s;
  title = `titleUnlockedBetween(claimed, level) ?? titleForLevel(level)`)
  with `See it` → `openAchievements()`, then `markLevelClaimed(level)`.
  Never lowers. Waits while celebrations are held (§4.1) unless adopting.
- **GoalWatcher**: on every store change while ready and not held, diff
  `completionSnapshot` against the previous (first snapshot silent):
  `completionEvents` → `celebrate(title:)` with `{completionTitle} · {name}`
  (`Goal reached`, `Project complete`, `{n}-day streak`), plus `, and {k}
  more` for several. While held, the baseline stays, so what the check-in
  completed is said once on the summary, and only if it is still complete
  then. Outside a hold it keeps the last celebration (`{ id, events }`,
  the id `celebrate` returned) while it can still be taken back: when a
  later snapshot shows any of its events undone (a goal or project no
  longer met, or its tracker gone; a streak back under its milestone),
  because of a second tap that undid it or a write the server refused and
  the store reverted, it calls `CelebrationCenter.retract(id)` (02 §3.8).
- **Celebration**: a pending celebration (handled once per id, then
  cleared) → haptic (web `haptic('celebrate')`, the vibration pattern
  `[12, 30, 12, 30, 24]` ms; natively `.success` via
  `sensoryFeedback`/`UINotificationFeedbackGenerator`, only if haptics on)
  and a toast of its title (success, 4 s). No confetti, no modal. It
  remembers which toast it pushed for which celebration id; when
  `retracted` names that id it dismisses the toast, so "Goal reached" never
  sits beside "A change couldn’t be saved and was reverted." (A retraction
  before the toast was shown just drops the pending or deferred one.)
- **ReconcileTimerWatcher**: for each new `timerConflicts` key
  `trackerUri::startedAt` (latched for the session), unless that tracker's
  page is the current route: toast `A timer was stopped on two devices` (info,
  8 s) with `Resolve` → `openTracker(uri)` with focus target `reconcile`.
- **Reminders sync** (§7.4): reschedule local notifications on launch, on
  active, on check-in config change, on time-zone change
  (`NSSystemTimeZoneDidChange`), and route a tapped reminder in-app.
- Dropped: `RouterBridge` (the router is a global object), `ScrollRestoration`
  (native stacks keep scroll), `useAppUpdater`/PWA reload, `useKeyboardInset`
  (SwiftUI keyboard avoidance), `SkipLink`.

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
again.`) maps to a fatal-start view with `Reload` re-running boot. "Your
changes are kept" is said only to someone who can have changes here: signed
in, or while the session resolves on a device that had one. A visitor on a
public page (§2.15) reads `Reload to try again.` alone, and the root view
`The app couldn’t start. Reload to try again.`

### 2.15 Signed-out public pages (D-22, P6.19; 00 §8 I-3)

A visitor who isn't signed in and opens a link to a profile (and its tabs),
a tracker (and its `/history`), a challenge or an entry (a check-in on the
feed, `/activity/…`) reads it read only (`publicPageOf`, §2.2): the same
reads a signed-in viewer makes, from the owner's PDS and the public AppView,
with no viewer DID. On iOS such a link arrives through `onOpenURL` or a
universal link once I-7 claims these paths; `RouteParser` already resolves
the routes. What each screen keeps and drops signed out is in its own spec
(12: a tracker; 13: a profile, a challenge, an activity page); this section
is the frame they share.

- **The flag.** `auth.signedOut` = `auth.isReady && !auth.isAuthenticated`
  (the web's `useSignedOut`): false while the session resolves. Never infer
  signed out from the store being idle or an own-records read saying wait:
  signed out the store never starts, so both hold for good.
- **The frame, `PublicShell`** (port of `PublicLayout.jsx`): a
  `NavigationStack` of public screens with no tab bar, sidebar, running
  clock, sync status, account or shortcuts (none of the shell's keys:
  nothing that writes can be opened from the keyboard). The screen brings
  its own title (window title `{its heading} · [App name]`, e.g. `Mira
  Okafor · [App name]`). The one bar with the way in, **`PublicBar`**:
  - phone: a bottom `safeAreaInset` bar (the landing's sticky foot), a
    container labelled `Sign in or create an account`, `Create an account`
    (secondary) and `Sign in` (primary) in equal halves at the large size,
    stacked when the width can't hold them (`ViewThatFits`; the web stacks
    under 360 px); toasts and a focused control clear it;
  - iPad: a top banner across the detail, the brand at the leading end (a
    button to the landing carrying `from`) and the pair at the medium size
    at the trailing end, inside the 1120 pt measure.
  Both push `CreateAccountView` / `SignInView` carrying `from:
  returnPathFor(path + query)` of the page, which both hand to `login`, so
  signing in returns to the page (through first run when it opens, §9.4).
  Never `login` from the bar itself: there is no handle, and a host would
  mean a new account. No sentence on the bar: the brand leads to the
  landing, which says what the app is.
- **Back** (`PublicBack`, port of `nav.js#usePublicBack(parent)`): `parent`
  is a tracker's or an entry's owner (`{ path: profilePath(did), label:
  "Profile" }`, the link's actor while the DID resolves), or nil for the root
  of a shared link (a profile, a challenge, a link whose handle no account
  has). Pushed within the public stack: the system back button. Opened cold
  with a parent: build the stack `[owner's profile, page]`, so Back pops to
  the profile (the native form of the web's replace). Opened cold with no
  parent: on a phone a leading toolbar text button `What is [App name]?` (it
  goes on, not back: a text link, no chevron; 10's text-link Back) → the
  landing carrying `from`; on iPad none (the banner's brand goes there).
  Never Friends, Groups or Trackers: none of them is public.
- **Moving on from a public page.** A link to another public address
  (`publicPageOf` non-nil: a tracker tile on a profile, the owner's profile
  from a tracker) pushes that public screen; any other address shows
  `SignInView` returning to it (`signedOutView`). A profile's tab change
  never adds a page to the stack (the web replaces the address signed out).
- **Nothing writes.** The screens draw no control that writes or needs a
  session (each spec's "Signed out" rows). Behind them: the store refuses
  every mutation with no account before any optimistic change and without a
  toast (02's `noAccount` guards); `OverlayCenter` refuses compose, log and
  report (§2.8); `SyncStatusView` draws nothing (§2.6); with no viewer,
  engagement checks deny (06 `canEngage`), so no Like, reply field or line
  about who may respond; report items return nil. Space reads never start
  (the `/space/…` form is not a public address).
- **Booting** is unchanged: while the session resolves `signedOut` is false,
  so a device with `hadSession()` gets the shell around a loading screen
  first (§2.1), then the public frame once nobody is signed in.
- **Signing in from here** follows the rule in §11: only the app's own
  authentication session completes a sign-in.
- **What 12 builds on this** (12 §9.4, a tracker and its `/history` read
  signed out): the bar (Create an account and Sign in, both returning to the
  page), the way back (a pushed page pops; a cold visit goes to the parent;
  with no parent a phone shows `What is [App name]?` and iPad nothing), and
  the per-page window title. 12's list, board, tracker page and settings
  hold `.loadErrorCard(active:)` while their own failed-load card is up, so
  `LoadErrorPrompt` stands aside (§2.10).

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
snapshot, and a `now` that updates once a minute (`TimelineView(.everyMinute)`
or a minute timer; also recompute on `scenePhase` active and on
`NSCalendarDayChanged`).

```
home.now
home.checkins   = homeCheckins(config, deviceFor, records, trackers, entries, laterFor, letGo, now)
home.soFar      = soFarToday(…, pending: checkins.pending)
home.newWeek    = newWeekReadings(…)
home.today      = todayTrackers(…)            { todo, done, all }
home.ledger     = weekLedger(…, order: [hero, upcoming, others…].ids, pending, pendingWord, hrefFor)
home.counts     = { live, archived, projects, projectNames }
home.letGo(cu) -> undo closure
```

### 3.2 Layout

**Phone (D1, D1b)**, one scrolling column (`ScrollView` + `LazyVStack(spacing:
12)`), top to bottom:

1. Header: kicker `dateLine(now)` (`Sunday 18 October`: weekday, day, month
   in the user's locale via `Date.FormatStyle().weekday(.wide).day().month(.wide)`),
   title `greetingFor(now)`: `Good morning` (before 12:00), `Good afternoon`
   (before 18:00), `Good evening`. Actions on the right: `Log` (secondary
   pill, plus icon; opens the log sheet's picker, `openLogSheet()`) and the
   bell (44 pt round `--fill` icon button → `/notifications`, a dot badge
   while anything is unread, accessibility label `Notifications, {n} new` /
   `Notifications`).
   The title shrinks to fit beside the two actions on a narrow phone (never
   below 26 pt; `.minimumScaleFactor`, one line).
2. The body for the special states (§3.3), or:
3. The check-in block (§3.4): catch-up cards, the hero (or the quiet
   upcoming / paused card), the other check-ins as rows.
4. If there is no hero: today's trackers (§3.5 `TodayTrackers`, sections
   `Still to log today`, `Logged today`); else `So far today`.
5. Only projects: the `Your projects` row.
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
list is non-empty. The rail is drawn only once the store is settled and
Home is not in the offline "haven't loaded" state, as the phone strip is:
before that an empty follow list means "not read", not "nobody followed".

Pull to refresh: `.refreshable { await store.refresh() }` (native addition;
NET, no-op offline).

### 3.3 The states before the day

`status` from the store; evaluated in this order (only one shows; the
friends strip still shows under some):

| Condition | View | Copy |
|---|---|---|
| `status == .error` | `Empty` (alert icon, live; `LoadRetry`, §2.10) | title `Your trackers didn’t load`; online text `Check the connection and try again.` with `Try again` (secondary, busy `Loading`) → `store.refresh()`; offline text `They load when you’re back online.` and no action |
| `.loading`/`.idle` | skeleton (hero block 300 pt tall, radius 32 on phone; 200/30 on iPad; three skeleton rows) | label `Loading your day` |
| settled, no live trackers, nothing archived, offline, and this device has never read the account (`loadedBefore` false) | `Empty` (alert icon, live) | `Your trackers haven’t loaded yet` / `This device needs a connection once to load them. Then Home works offline.` |
| settled, no live trackers, some archived | `Empty` | title `Your tracker is archived` (1) / `Every tracker is archived`; text `Unarchive one to log it here again, or make a new one.`; action `See archived trackers` (secondary) → Trackers with the archived section expanded |
| settled, no live trackers | `Empty` (plus icon) | title `Nothing to track yet`; text `Make your first tracker. Then log it here in one tap, or let a check-in ask you about it.`; action `New tracker` (primary, plus icon) → New tracker cover |

`loadedBefore` (the web's `useHomeModel`, as built): `loadedAt != nil ||
store.checkinsKnown`, i.e. a load came back this session, or the snapshot
was saved after a load that read the check-ins record. An empty snapshot
saved after a first load that failed is "haven't loaded"; an empty one from
a real load is the account as it is (Nothing to track yet, or every tracker
archived), so a loaded empty account never reads as unloaded offline.
`New tracker` stays reachable offline.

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
  {check-in name, lowercased} go` (`check-in` when unnamed; info, 6 s) with
  `Undo` (restores Later / removes the let-go key).
  As the web does, put a word joiner (U+2060) after each hyphen of the
  lowercased name (`evening check-\u{2060}in`), so "check-in" never breaks
  across lines in the toast; tests compare this exact string.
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
when this device really reminds: the web passes `remindersLive` (push can
reach this device now) into `homeCheckins` and `remindsHere`; natively
`remindersLive` is true when notification permission is authorized and the
check-in's local notifications are scheduled (§7.4).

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
  order; an auto-tracked tracker shows only once it has something today.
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
  subtitle `trackerSubtitle(…)` (the reading · `automatic` · `your private
  space` / `private group` / `open to anyone` (`spaceRowWord`, by the
  group's row) or `off your profile`; a held tracker draws 00 §4.3's
  `HeldRowNote` (`Shared/HeldLines.swift`, file 12 §2.5): one whose group
  is closed to you shows the held words in place of the reading (`Its
  group isn’t open to you`, …) and no one-tap action, one held until it can
  sync keeps its reading with ` · may be out of date`; on iPad the off-profile word is dropped when the
  ledger footnote already says it), tapping the row opens the tracker page.
  Readings (`rowReading`): a yes/no reads its streak (`13-day streak`) or
  `Done today` / `Not done today` / `Not done yet`; a clock with time today
  `1h 06m today`; a rating not given today `Not rated yet`; an amount with no
  reach target and nothing today `Last {71.4 kg} yesterday` / `Last {71.4 kg}
  on {Mon 12}` (`dayName`: short weekday + day of month) /
  `Nothing logged yet`; else the shared `trackerReading` (`0 of 20 km`
  zero-normalised: a leading `0.0… of ` becomes `0 of `). A connected
  tracker's reading drops a trailing ` · auto` before `automatic` is added.
- The one-tap action (`oneTapFor`, TrackerKit; binding `OneTapAction` app):

| Tracker | Visible | Accessibility | Does |
|---|---|---|---|
| number · yes/no | a check glyph, toggle (pressed when done) | `{name} done today`, one fixed name, with `.isToggle` and `.isSelected` while pressed (done), so the state is said by the trait, not the name (`oneTapFor`'s `ariaLabel` and `pressed`, 05) | `tapToggle(t, entries)` (haptic) |
| number · count | `+1` (plus glyph) or `+{step}` | `Add {step} to {name}` | `stepCounter(t, step)` (the only tap path; serialised) |
| number · amount/rating | `Log` | `Log {name}` | `openLogSheet(uri)` |
| time, not running here | play glyph + `Start` (wide) | `Start the clock on {name}` | `startClockWithToast(t)` (starts in the last session's category; if another clock ran, toast `Logged {1h 06m} of {Other}. {Name} is running now.`) |
| time, running here | stop glyph + `Stop` (wide, solid) | `Stop the clock on {name}` | `stopClock()`, then toast `Logged {formatDurationPadded(secs)} of {name}` (success, 2.5 s); busy while stopping |
| list, dataset | `Log` | `Log {name}` | `openLogSheet(uri)` |
| game, project | `Open` | `Open {name}` | open the tracker page |
| archived, connected | no action | | |

  Pressing pins the row (steady split) before acting.
- Trackers in a space among them: a `PrivacyNote(kind: .space)` after the
  list, `HomeModel.spaceSentence(items)` over each `{ name, kind, open }`
  (`kind` the group's `GroupKind`, nil in your own space; `isOpen` from the
  hosted row, `HomeToday.jsx:188`; final sweep S2). A group is never called
  a space, and a hosted group its admins opened to anyone isn't private, so
  it is left out of the sentence, and its row says `open to anyone`. All in
  your own space → `{Name} is in your private space.` / `{A and B} are in
  your private space.`; all in groups this app made → `{Name} is in a
  private group.` / `{A and B} are in private groups.`; all in groups with
  an Open Social group among them → `{Name} is in a group.` / `{A and B} are
  in groups.`; a mix with your own space → `{A and B} are in your private
  space or a private group.`, or `… or a group.` once an Open Social group
  is among them (the fixture: `Resting pulse, Crew km and Cycling are in
  your private space or a group.`); more than three names → `{n} of these
  are in …` with the same ending; followed by
  the not-encrypted sentence (`SpaceCopy.notEncrypted`, one constant; D-8
  decided, 00 §8 I-1). Nothing when every one left out was open.

#### `SoFarToday` (D1, when a hero exists)

Section `So far today`, rows (32 pt RowIcon + name + value at the right):
what was logged today, in check-in order then the rest, leaving out what a
check-in still asks (`pending`), projects and archived trackers. Value
(`dayWords` + time of the last stamp): `Done · 07:12`, `71.4 kg · 07:05`,
`1h 06m` (time: no clock), `A note` / `3 notes · 18:40`, `Done · 07:00`
(dataset), `{n} played · …` (game), a rating's word (`Good · 21:02`),
`Not done · 08:10`. Rows are static (no tap) as D1 draws.

#### `NewWeek` (Mondays, D1b)

Section `A new week`, same row style: trackers with a weekly goal, value
`0 of 20 km · last week 20.0`, `0 of 3 · last week 3`, `0m of 2h · last
week 1h 30m`.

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
an amount or a time: `Run 8.4 km, Water, Meditate`; never a score). `live`
is the app's one AppView signal (the web's `useFriendsAppView`; 13): true
for the session once any Following read, Home's or the Friends screens',
came back with items. Coming back online reads again; `failed` is a read
that didn't come back, and `retry` reads again.

`friendsQuiet` (exact copy), first match in this order:

| Condition | Words |
|---|---|
| AppView not configured | `Friends’ check-ins are coming online.` |
| following nobody | `Follow people to see their check-ins here.` |
| people already read | `''` (rows show: offline, while a read runs again, after one that failed) |
| offline | `Friends’ check-ins load when you’re online.` |
| loading | nil (skeletons) |
| the read failed | `Friends’ check-ins didn’t load just now.` (`FRIENDS_FAILED`), drawn with the alert icon in ink |
| nobody today, `live` | `No one you follow has checked in today.` |
| nobody today, not yet `live` | `Friends’ check-ins are coming online.` |

- **Phone strip** (D1, under the day): a 56 pt card row with an avatar stack
  (initials on `--avatar`, never coloured) and `3 people checked in today` /
  `1 person checked in today` (`friendsCountText`), → Friends; with no rows
  the quiet words as the row's title (the failed words after the alert
  icon), → Friends; nothing while loading.
- **iPad card** `Friends today` with action `See all` (→ Friends): loading
  `Loading friends` (two skeleton rows); the quiet line; after a failed
  read the alert icon, `Friends’ check-ins didn’t load just now.` and a
  `Try again` text button (busy `Loading` while it reads again, so focus
  stays on it; if that read fails too focus stays there, and one that comes
  back moves focus to the first person, else to `See all`); or up to five
  rows: avatar (36), name, `what` on one line truncated with an ellipsis
  (the accessibility label reads it whole), the time (`20:12`) at the
  right, → their profile.

### 3.7 The week ledger (iPad, DD1; `weekLedger`)

A `Card` titled `This week` with action `All trackers` (→ Trackers),
containing the `Ledger` (DesignSystem; a real grid, `Grid` with
`GridRow`s, horizontally scrollable when it doesn't fit; label `This week,
scrolls sideways` on the scroller when it overflows).

- Caption (accessibility only): `{Every tracker | Your trackers outside
  spaces}, Monday to Sunday` + `, grouped by check-in` only when there is
  more than one group or any check-in exists (the second form when a live,
  non-project tracker in a space was left out).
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
  3.3`, `14.1 of 20 km`, `2 of 3`, `2 notes`, `−0.4 kg`, `4h 31m`.
- A connected tracker that isn't counting (the store's
  `connectionNote(for: uri)` `uncounted` or `undated`, file 12 §10.9):
  `HomeModel.notedLedger(ledger, noted)` makes its row's every day an
  unmarked `future` cell whose hidden words are `Not counted`, and its This
  week column `Not counted` (`HomeModel.notCounted`, the web's
  `NOT_COUNTED`), never a week of zeros read as
  fact.
- Footnote (`PrivacyNote` eye-slash or globe): `{visibilitySentence}
  {Dashed days are still to come tonight.}` e.g. `Mood is off your profile.
  The rest is public. Dashed days are still to come tonight.`; `All of these
  are public.`; `All of these are off your profile.`
- Column widths: wide set (min 620, name 132, summary 118) when the card is
  ≥680 pt wide, else tight (572/112/100). Row-name targets should be 44 pt
  tall on iOS (the web's 37 pt pitch is a recorded gap).
- Hidden when empty (`ledger.empty`).

### 3.8 The challenge card (iPad rail, `HomeChallenge.jsx`)

Shown when you joined an active challenge and the store is settled. The
challenge is picked by `JoinedChallenge` (app view model, port of `hooks/useJoinedChallenge.js`,
also used by the summary's race row, §5): of every challenge you joined
(your participations), yours from the store and the rest read as a
challenge's page reads them (13's challenge record read: a public one off
its owner's PDS, once a session each, and kept on the device so it still
counts offline; one that couldn't be read is tried on the next visit), then
`pickChallenge` (active, ending soonest). Optional `trackers:` (a set of
tracker URIs) keeps only the participations of those trackers. A challenge
in a group is read across the group's members (13 §7.2's group read) and
scored from their repos.

- Head (a button to the challenge): `RowIcon` in the challenge's colour with
  its glyph; `h2` name (`Challenge` fallback); meta `{Group challenge |
  Private challenge | Public challenge | Challenge} · {13 days left}` (`Group
  challenge` in a group of either kind; `Private challenge` in a space that
  isn't a group, which only a sign-in that opens every space reads, so a
  space is never called a group; `HomeChallenge.jsx`, wave 6e L13,
  `a1a2ca3`; `ChallengeView.whenText`,
  which is nil past the window or with no window: then the kind alone, never
  a dangling ` · `).
- Standings (`Standings compact`, label `Standings`): the top three, your row
  swapped in as third when you're lower; names `You` / the member's name /
  `A member`; values via the board's formatter; bars by fraction of the best
  (inverted for lower-is-better). A member with nothing logged yet
  (`current` nil, `Groups.readingOf`) has no figure and no bar, and is no
  part of the best (never `0 kg`). A group board read in part ranks nobody
  (`Groups.rankedBoard` empty), so the card gives your own figure instead. Shown when there is more than one row
  (space boards: any row). A board of days (a streak, or a board that
  measures days) reads its figures as days (`daysFmt`, the hidden word
  ` day` / ` days` after each), never the template's unit.
- While nothing is ranked yet on a board that is read (a group's, or a
  public one where the AppView can measure it): **loading** two skeleton rows labelled
  `Loading the standings` (and the note waits); **offline** the note `The
  standings load when you’re online.`; **failed** (online, not loading, the
  read didn't come back) the alert icon, `The standings didn’t load just
  now.` and a `Try again` text button.
- Otherwise, when you have a figure (your `status.current` is a number,
  `readingOf`; nil, nothing logged yet, draws no line rather than `You 0
  km`): `You {47.6 km}` on the label tint (`{n} days` on a streak).
- Note line: the gap in ranks, `HomeModel.rankLine(ranked, v, fmt, unit)`
  = `groups.gapWords` + `.` (05, 06), read off the board's own ranked rows
  as the challenge's page reads them (ties share a rank; a lower-is-better
  board counts down): `4.4 km to 2nd.`, `6.3 km ahead of 2nd.`, `Level with
  2nd.`; else the waiting words: offline as above; `Standings come online
  soon.` (a public board the AppView can't measure yet, or one answered
  empty before the AppView is known to be live); `Nobody else has logged
  anything for it yet.` (answered empty, AppView live). Then, when
  tonight's or today's check-in asks the counted tracker, `{Tonight|Today}’s
  check-in asks for {Run}, and it counts.` (the tracker's name as typed;
  `it` without one).
- Try again and coming back online with nothing ranked rebuild the card's
  model so the board reads afresh (a board already showing stays as it
  is). After Try again focus waits on the card's head, and returns to Try
  again if that read fails too.
- A challenge in a space: `PrivacyNote(kind: .space(notEncrypted:))`, unless
  today's list already showed one, led as the challenge's page leads it (a
  group is never called a space): an app-made group `Only the group’s
  members can see these standings.`; a hosted group
  `SpacesView.hostedStandingsLead(row)` (`hostedLead`, or `hostedOpen` once
  its admins opened it); your own space `These standings are in your
  private space.`; any other space `These standings are in a private
  space.` (`HomeChallenge.jsx:217-226`). Neither of the last two is reached
  today: your own space's type declares no challenges, so only a sign-in
  that opens every space, or a space of a type this build doesn't know,
  could read one there.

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
back to the summary of `start.rkey`; else it dismisses the cover. Leaving
writes nothing (the occurrence stays without `finishedAt`).

### 4.2 Before the first card (`NotAsking`)

The engine's `phase` (`loading | unloaded | unread | missing | empty | none
| ready | lost`, plus the request to show the summary). Every phase is drawn
in the one FocusScreen on the **check-in surface** (the dark page, as its
boot screen is), so a state that can't open never flips to a light page and
the focus the cover gave the screen stays when the occurrence opens; only
the content changes. Each state is an `Empty` (plain tone):

| Phase | View | Copy |
|---|---|---|
| `loading` (waits for this session's first load, or 8 s, or offline; also `ready` while there is no current card yet) | title the check-in's name, a skeleton card in `--checkin-raised` | `Opening {evening check-in}` (the whole name lowercased; accessibility) |
| `unloaded` (the store's first load failed with nothing cached: `status == .error` while loading) | alert icon, live (`LoadRetry`, §2.10) | `Your trackers didn’t load` / online `Check the connection and try again.`, offline `They load when you’re back online.` / `Try again` (online only, busy `Loading`) + `Home` (secondary online, primary offline) |
| `unread` (no such check-in in the store, and the check-ins record wasn't read: `!store.checkinsKnown`) | alert icon, live (`LoadRetry`) | `Your check-ins haven’t loaded yet` / online `This device couldn’t read them just now.`, offline `You’re offline, so this device can’t read them yet.` / `Try again` (online only) + `Home` (as above) |
| `missing` (the check-ins record was read and this one isn't in it) | | `This check-in isn’t here` / `It may have been deleted.` / `See your check-ins` → Check-ins list |
| `empty` | | `Nothing to ask in this check-in` / `Its trackers are archived, auto-tracked or gone. Choose what it asks in its settings.` / `Change what it asks` → its setup |
| `none`, paused | | `This check-in is paused` / `It won’t ask until you resume it.` / `Open its settings` |
| `none` | | `Nothing to ask right now` + `Everything it asks is logged today.` (logged) / `There’s nothing more to ask today.` (no next) / `It asks next at {HH:MM}{ tomorrow | on {Weekday}}.{ This device will remind you.}` (the reminder words only while `remindsHere` with `remindersLive`, §3.4) + `Home` → dismiss to Home |
| `lost` (the server refused the occurrence for good and the store undid it) | alert icon, not live: the store's toast says why and is what VoiceOver hears | `This check-in couldn’t be saved` / `Try again, or leave and come back to it later.` / `Try again` → `retry()` (focus moves to the screen first while it opens afresh; when the occurrence is turned down, or a retry is lost again, focus comes to Try again unless it is already somewhere on the page) |
| `summary` | (no view) | the engine asks to show today's summary |

`missing`/`empty` re-resolve when a later load lands (`settledAt` changes).
`unread` re-opens (back to `loading`) once a load reads the check-ins record
(`checkinsKnown`) or the check-in appears; a load that can't leaves the card
as it is. In `unloaded` and `unread`, `retry()` is the store's `refresh()`
(the card stays up meanwhile and a load that lands opens the occurrence);
in `lost` it opens the occurrence afresh. Only a check-ins record that was
read can say a check-in isn't there.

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
   for later`), then `Undo` and `Add a note` text buttons (accessibility
   `Undo Mood`, `Add a note to Mood`). Long readings wrap.
4. **The card** filling the remaining height, the next card's colour peeking
   16 pt behind it at the bottom (`peekColor` = next asked tracker's label).
   The screen passes `CheckinCard(position: "Question \(n) of \(total)")`
   from the flow's progress (10 §9.11: never drawn, read as the question's
   value; nil when there is no progress).
5. The foot hint under the card (phone only): amount `Drag the number, or tap
   it to type`; workout with more than one row `Each lift is saved as its own
   row` (a workout: has sets or reps) / `Each row is saved on its own`.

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
  `2 of 3 this week` (workout with a weekly streak goal), `Last note
  yesterday` / `Last note Thursday` (note/choice), `3 of 7 steps` (project).
- **Question** (the screen's `h1`, Gabarito 800, 40/44 phone, 48/52 iPad):
  `questionFor(t, kind, day:)`: the tracker's own `prompt` (D-1), with
  `today` replaced by `yesterday` / `on Thursday` on another day's card;
  else by kind: rating `How was {name} today?`; amount/count `How
  many {unit} today?` or `{Name} today?`; time `How long for {name} today?`;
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
amount/time `No {name} today` (`No run today`); workout `No training today`
(a workout: its fields include a `sets` or `reps` key) / `No {name} today`;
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
| amount | `AmountInput` (drag sideways, arrows, tap to type) starting at `amountStart` (the answer being changed; on an empty day the pick that reaches a weekly sum goal; else the last value before this day; else the first pick; else 0); step one unit at the tracker's precision; min/max from `entry.min/max`; quick picks `amountPicks` (≤3: presets that set, plus the one that reaches the weekly sum goal with sub `reaches {20}`); label `{Name}, in {unit}`; primary `Log {5.9 km}` (white on the card) | `{ value }` with value > 0; a 0 shows `Set an amount above 0 first, or say no below.` (status line) and writes nothing |
| note | `NoteInput` (5 rows phone, 4 iPad; max 3000), placeholder `A line for {name lowercased}`, button `Log the note` / `Save the note` (changing) | `{ text }` → `addListEntry(t, { text, date })` or `editListEntry` |
| choice | the vocabulary as `Pick`s on the card (group labelled by the question); reviewing marks the chosen one | `{ choice }` → `addListEntry(t, { choice, text: pendingNote, date })` or `editListEntry` |
| workout | `RepeatForm`: title `Same as Thursday?` / `Same as yesterday?` / `Same as 12 October?` / `Same as last time?` / `Same as earlier today?` (`sameAsTitle`), last session's rows (`Squat · 5 × 5 · 80 kg`), `Log the same again` (white) and `Change it first` (outline). Reviewing: `What you logged`, `Keep it` (→ next), `Change it`. No previous session: the form opens directly. | `{ rows: fields[][] }` → one `addRow` per row (note on the first); changing in place `rowChanges` (edit/add/remove) |
| time | three modes (below) | `{ seconds, category }`, `{ start: true, category }` or `{ stop: true }` |
| project | `Next step: {title}` + `Mark {title} done` (white); no manual step: `No step to tick off here. Its page has every step.` + `Open {Name}`; reviewing `A step is ticked off. Change steps on its page.` + `Keep it` | `{ milestoneId }` → `toggleMilestone` |
| game | `Scores are kept on its page. A game you log there {today | for Sunday} counts here.` + `Open {Name}` (opens the tracker page over the flow); reviewing `Played {today|yesterday|on Thursday}. Scores are on its page.` + `Keep it` | none: a game played that day is linked automatically (§4.7) |

**WorkoutFormView** ("Change it first", inline on the card; port of
`WorkoutForm.jsx`):

- Rows from the previous session (or one blank row); each row a group
  (accessibility label the row's name: its naming field's value, else `Row
  {i}`) with one control per field: `toggle` → a checkbox; `choice`/`rating`
  → a menu `Picker` with `Not set` first; others → a text field (decimal
  keypad for numbers). Field label `{Label}` or `{Label} ({unit})`; required
  ones say so to VoiceOver (`required`). On iPad a row is one line.
- `Remove {row name}` (×) per row when there is more than one; focus moves to
  the next row, else `Add a row`.
- `Add a row` (outline, plus) adds a blank row and focuses its first field.
- Validation on submit: the first filled row missing a required field →
  `{Squat} needs {weight and reps}.` (alert, focus to the field); nothing
  filled → `Fill in at least one row.`
- Foot: `Cancel` (back to the repeat view; only when there was one) and the
  primary `Log` / `Log 1 row` / `Log {n} rows` (or `Save …` when changing),
  busy while writing.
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
  done`, `played`); a no → the no lower-firsted (`no run today`, or `not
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
- **Context column** (`CheckinPanel`s, iPad; the column is named `About
  {name}`, `"About \(name)"`, after the card's tracker, as the web's
  `aria-label`): rating → `{Name}, this week`
  with the dark `MiniLine` and the note `Average 3.3. Yesterday: Good.`
  (`Saturday: Good.` on a catch-up); amount/count/time with any value this
  week → `{Name}, this week` with `MiniBars` (time in minutes, `{v}m`;
  amounts `{v} {unit}`); yes/no with past days → text `Done {k} of {n}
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

State: `phase`, `none {next, paused, logged}`, `rkey` (the occurrence),
`view` (a card you went back to), `enter` (`forward`/`back`), `last` (the
undo plan), `sessionLater` (this visit's Later URIs), `notes` (pending notes
by URI), `busy`.

Opening (once per cover; again on `retry`):

1. Wait until the store is ready and settled (a load came back this session,
   or offline, or 8 s passed). `store.status == .error` while waiting →
   `unloaded`.
2. No such check-in → `missing` when the check-ins record was read
   (`store.checkinsKnown`), else `unread`. Nothing it could ask today and no
   `start.rkey` → `empty`.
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
  else `logNumber(t, scaled, op: .set, date:, note:)`.
- note/choice: `addListEntry` / `editListEntry`; workout: `addRow` ×n /
  `rowChanges` edit-add-remove; time: `addTimeEntry` with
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
the day and `restoreEntry` the previous; appended → delete added, restore
edited/removed; a started clock → `cancelClock`, restore the clock it
stopped (`restoreClock`) and delete that session; a milestone → toggle back;
skip → restore removed entries; then put the occurrence's answered/skipped
state back as it was. Shows that card again.

Linking (D-19): while ready and not busy, a time card answered with the
clock gets its session linked when it appears (stopped anywhere), and a game
card still asking is answered by a game played that day on its page that no
other occurrence of this check-in claimed.

Seeding the strip on resume: the newest answer written after the
occurrence started (by entry `createdAt`) becomes `last` (not for an
already-finished occurrence, a card reopened from the summary, or when an
undo was carried in).

Finishing: when nothing is left but cards put off this visit, and the
occurrence has at least one done item (and, for an anytime or count
check-in started in this visit, something was actually answered or skipped),
`finishOccurrence(rkey)`, then show the summary with the last undo plan
carried (`{ ...plan, text, name, reopen }`). Preload nothing (Swift).

Lost: the occurrence existed and vanished after a load while the store is
ready → phase `lost`.

### 4.8 Check-in accessibility

- The question is the screen's `h1`; when the card changes (not on the
  first card) move VoiceOver focus to it (`@AccessibilityFocusState`), after
  the transition.
- The progress: `.accessibilityElement()` with label `Check-in progress`
  and value `Question 3 of 6`; `.accessibilityAdjustableAction` not used.
  The question heading itself carries the same words (the web's
  `position`, `aria-describedby`): the screen passes `CheckinCard(position:)`
  (§4.3) and the card reads it as the heading's accessibility value (10
  §9.11), not a hint, which VoiceOver users can turn off, so moving focus
  to a new card says where it is.
- The undo strip's words are announced when they change
  (`AccessibilityNotification.Announcement("{Mood: Good}")`); its buttons are
  not re-read.
- RatingInput: one element per answer named `4, Good` with `.isButton`, the
  logged one `.isSelected`; or a single adjustable element whose value is
  the focused answer and whose activate logs it (VoiceOver users then swipe
  up/down to choose and double-tap to log).
- AmountInput: an adjustable element (`.accessibilityAdjustableAction`) with
  value `5.9 km`; double-tap opens the text field.
- Every foot button ≥ 44 pt; Back says `Back` (disabled reads dimmed).
- Custom actions on the card (rotor): `Back`, `Add a note`, `Later`, and the
  no, so VoiceOver users needn't swipe to the foot.

---

## 5. The summary (`CheckinDone.jsx`, D3)

`FlowRoute.checkinDone(id, rkey, last)`; no top bar (the end of the flow).
Esc / Done → Home (dismiss the cover). Releasing celebrations here says what
the check-in completed (goal, level). Held composer previews open here.

Occurrence: `rkey` from the route, else `summaryOccurrence(id, records,
today)` (today's newest started, else yesterday's).

States, in this order, each in the summary's column (its hidden heading the
check-in's name):

- **The first load failed** (`store.status == .error`, nothing cached) or
  **the check-ins record unread** (`status == .ready`, no such check-in,
  `!store.checkinsKnown`, and a load came back this session or the device is
  offline; while a load is still out it is the skeletons below): `Empty`
  (plain, alert icon, live; `LoadRetry`, §2.10), title `Your trackers didn’t
  load` / `Your check-ins haven’t loaded yet`; text for the first: online
  `Check the connection and try again.`, offline `They load when you’re back
  online.`; for the second: online `This device couldn’t read them just
  now.`, offline `You’re offline, so this device can’t read them yet.`;
  actions `Try again` (online only, busy `Loading`) and `Home` (secondary
  online, primary offline).
- Store not ready (or the record still unknown with a load out) →
  skeletons (150×14, 240×38, three rows), label `Opening the summary`.
- No check-in → `This check-in isn’t here` / `It may have been deleted.` /
  `See your check-ins`.
- No occurrence → `Nothing checked in yet today` / `When you answer it,
  every answer shows here.` / `Start {evening check-in}` (opens the flow).

Layout (phone, D3; on iPad the same column, **max 560 pt**, centred on the
`--page` background (the summary has no canvas or surface panel), 40 pt more
top padding, the foot at the column's bottom):

1. Sync pill (if any).
2. Date line `Sunday 18 October` (`longDate`), title `That’s today.` /
   `That’s {Sunday}.` (h1; its accessibility label starts with the
   check-in's name, `Evening check-in: That’s today.`, since the visible
   words don't say which), line `summaryLine`: `Five answered, one for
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
4. **Streak card** (`--fill`, **24 pt radius** `--r-card`, 16×20 padding,
   value 28 pt): `Check-in streak`, the value
   (`24 days`, `1 day`, `6 weeks`, `1 week`), the rule (`Days you checked in.
   One rest day a week is fine.` (times, random, count of 1 a day) · `Days
   you checked in {twice | n times}. One rest day a week is fine.` (a daily
   count above 1) · `Weeks you checked in {once | twice | n times}.` (a
   weekly count) · `Days you checked in.` (anytime)); hidden when the streak
   is under 1; accessibility label `Check-in streak, 24 days`.
5. **Race row** (card row → the challenge) when an answered tracker counts
   in an active challenge: title `Now 2nd in Autumn kilometres` (only when
   the board has someone else on it; else just the name, `A challenge` when
   unnamed; ordinals `1st 2nd 3rd 4th … 11th 12th 13th … 21st`), subtitle
   `53.5 km in October` (start and end in the same calendar month, month in
   the user's locale) / `… so far`. The challenge is
   `JoinedChallenge(now, trackers: the answered trackers' URIs)` (§3.8):
   among the participations of the answered trackers, the active one ending
   soonest (`pickChallenge`), so an ended or upcoming challenge on the same
   tracker can't hide the active one; the row shows only while it is
   active, ranked from that challenge's board (`raceRank`).
6. The one privacy sentence (`privacySentence` over the answered trackers):
   `Your answers are public.` / `{Name} is public.` / `Your answers are off
   your profile.` / `{Name} is off your profile.` / `Mood is off your
   profile. The rest is public.` / `{Four} of these are off your profile.
   The rest is public.`
7. Foot (bottom bar, rule on top): the carried undo strip (`{Run}: {5.9 km}`
   + `Undo`, accessibility `Undo {Run}` / `Undo the last answer` → reopen
   the flow on that card and revert it there; shown only
   when the carried plan's occurrence is the one on screen and its tracker is
   in this check-in); then a
   secondary (`Carry on` while questions are still to ask, resuming the flow,
   else `Share to Bluesky` when something was answered (composer with
   `checkinSummaryPayload`: only public, non-space answers; dataset as row
   names; the streak only when `preferences.showStreak`)), and the primary
   `Done`.

---

## 6. Check-ins list (`Checkins.jsx`; `/check-ins`)

Pushed on the You tab (from You's `Check-ins · 3` row, a tracker page's
"Asked in", Settings). Sub-page: back button to the opener, named for it
(`You` or `Settings`, the web's `useYouBack`), title `Check-ins`.

States:

- Unknown and settled (read failed or offline before it ever loaded):
  `Empty` (alert, live; `LoadRetry`, §2.10) `Your check-ins haven’t loaded
  yet` / `You’re offline, so this device can’t read them yet.` or `This
  device couldn’t read them just now.` + `Try again` (online only,
  secondary, small, busy `Loading`) → `store.refresh()`.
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
  (`PrivacyNote` globe): `Anyone can look up when you checked in and what you
  said no to, but the times stay on this device.` (on iOS always this line:
  reminders stay on the device, §7.4).
- At 32: `You have 32 check-ins, the most there can be. Delete one to make
  another.`
- Actions: `New check-in` (hidden while ordering and at 32) and, with more
  than one, `Change the order` / `Done`. Ordering: native `List` with
  `.onMove` in `EditMode.active`, **plus** explicit `Move {Name} up` / `Move
  {Name} down` buttons (VoiceOver, keyboard): each move writes at once
  (`reorderCheckins(ids)`, offline-first), keeps focus on the moved row's
  button and announces `{Evening} moved up, 1 of 3.` Ordering needs two: if
  a sync leaves one (deleted on another device), the list leaves the mode
  and `New check-in` comes back.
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
(same copy as §6, its Try again through `LoadRetry`); missing `This check-in isn’t here` / `It may have been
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
6. **Save bar** (bottom `safeAreaInset`, shown for a new check-in or when
   dirty): form error line (alert icon) if any; `Cancel` (new) / `Discard`
   (existing) and `Create check-in` / `Save changes` (busy `Saving`).
   Save: validate (`validateDraft`; focus and scroll to the first error in
   order name, trackers, times, days, window), then `createCheckin` /
   `updateCheckin(id, …, paused)`, `setCheckinDevice(id, deviceFromDraft)`,
   `setTrackerPrompt` for each changed question, then toast `Created the
   {Name} check-in.` / `Saved the {Name} check-in.` and pop. Store refusals:
   `Your check-ins haven’t loaded yet. Try again in a moment.`; `You have 32
   check-ins, the most there can be. Delete one to make another.`; `This
   check-in was deleted, on this device or another, so there’s nothing to
   save it to.` The store's own toast for a space tracker: `Trackers in
   {place} can’t be in a check-in.`, `{place}` by where they are
   (`Groups.placesWords(spaces, me: did)`, 06): `your private space` (your
   own), `a private group` (a group this app made), `a group` (an Open
   Social group), or both joined by ` or `, and `a private space` for
   someone else's (02 owns the leak words; `trackerStore.js#privatePlace`,
   wave 6e L11, `a1a2ca3`).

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

`ReminderScheduler` (app; the moment maths in TrackerKit
`LocalReminderPlanner`):

- For each check-in with `remind == true` on this device: `times` →
  `UNCalendarNotificationTrigger` (repeats) per time × weekday in `days`,
  using the earliest `count` device times; `random` → the same seeded
  moments the app computes (`randomMinutes(id, date, count, window)`, the
  LCG seed in `utils/checkin.js`) for the next 7 days as one-shot triggers,
  so a notification fires exactly when the hero says a moment came.
- Respect pauses (`paused`, `pausedUntil`, `pauses`): no requests inside a
  pause.
- Identifier `checkin.{id}.{date}.{n}`; when an occurrence finishes, remove
  its pending and delivered requests. Stay under iOS's 64 pending requests
  (roll the 7-day window; refresh on launch, foreground, `BGAppRefreshTask`,
  config change, time-zone change).
- Content: title `{Evening check-in}`, body the hero's words at that moment
  (`6 to go · About 2 minutes`), category `CHECKIN` with actions `Start`
  (foreground, opens `/check-in/{id}`) and `Later` (dismiss). Thread by
  check-in. `interruptionLevel = .active`. Never put tracker answers or
  notes in a notification.
- Tap routes in-app through `AppRouter` (a form's leave guard still asks).
- `remindsHere(checkin, device, live)` (Home's and the flow's "This device
  will remind you") = switch on (`device`) **and** `live` (authorization
  `.authorized/.provisional` and requests actually scheduled: the native
  `remindersLive`, C-12, C-75) **and** eligibility `ok`; `homeCheckins`
  takes the same flag as `remindersLive:`.
- Sign-out removes all requests and the device settings.

---

## 8. The log sheet (`screens/log/*`, D4b; `openLogSheet`)

Opened with `OverlayCenter.openLogSheet(trackerUri:, date:, rkey:, edit:)`
from Home's `Log`/`Log something`, a one-tap `Log`, a tracker page's foot
and History's Edit, Trackers' rows, a `…/log` permalink, and App Intents.
Sheet on phone (`.medium`/`.large`), centred form sheet on iPad (520 pt).

### 8.1 No tracker yet: the picker

- Title `Log something`, description `Pick a tracker.` (dropped while the
  picker has nothing to offer).
- List `Trackers` of every tracker that takes an entry by hand
  (`loggableTrackers`: not archived, not connected, not a project): RowIcon +
  glyph, name, reading (`boardTiles.rowReading`); tap picks it and moves
  VoiceOver focus into the step (to its input).
- With nothing to pick, the picker says why (`pickerEmpty`, then
  `emptyWords`), first match:
  - **failed** (the first load failed, `status == .error`): the alert icon
    and `Your trackers didn’t load. Check the connection and try again.` /
    offline `Your trackers didn’t load. They load when you’re back
    online.`, announced once and again after each Try again that fails
    (`LoadRetry`, §2.10; when the list lands focus goes to its first row,
    else the sheet's title);
  - **unloaded** (offline, and this device never read the account: no
    `settledAt`, no `loadedAt`, no trackers, `!checkinsKnown`): `Your
    trackers haven’t loaded on this device yet. Connect once to load
    them.`;
  - first load still out (an empty snapshot, online): three skeleton rows
    (`Loading your trackers`);
  - **archived** (every tracker is archived): `Your tracker is archived.
    Unarchive one to log it here again.` (one) / `Every tracker is
    archived. Unarchive one to log it here again.`;
  - **itself** (the live ones log themselves or are projects): `Your
    trackers log themselves, so there’s nothing to log by hand.` (no
    projects) / `Your projects are ticked step by step on their pages, so
    there’s nothing to log here.` (all projects) / `Your trackers log
    themselves, or are projects ticked on their pages, so there’s nothing to
    log by hand.` (both);
  - **none** (no trackers): `No tracker takes an entry by hand yet. Make
    one, then log it here.`
- Foot: `Cancel`, then by the reason: `Try again` (failed, online; full
  width, busy `Loading`); `See archived trackers` (archived; full width →
  Trackers with the archived section open, closing the sheet); `New
  tracker` (plus; none or itself, once the picker is ready; closes the
  sheet).

### 8.2 A tracker picked

Head: leading RowIcon + glyph; title (`sheetHeading`): `Log {Run}`, `Rate
{Mood}`, `Add a note to {Garden log}`, `Write in {Journal}`, `Pick one for
{Word}`, `Add a session to {Reading}`, editing `Edit {Name}`; description the
tracker's head figure (`This week: 14.1 of 20 km`).

Refusals (`refusalFor`): archived `{Name} is archived. Unarchive it to log
again.` (foot `Close` + `Unarchive` in the label solid → `toggleArchive`);
connected `{Name} logs itself from {source}, so there’s nothing to log by
hand.` (`Close`); project `{Name} is a project. Tick its steps on its page.` +
`Open {Name}` (`Close`); gone `This tracker is gone.` (`Loading the
tracker…` while not ready).

Body, top to bottom:

1. Day: editing → the day's line (`Saturday 17 October`, `longDay`); else
   `DayPicker`: chip radios `Today` · `Yesterday` · `Pick a day` (the last
   adds a `DatePicker` `Which day`, max today; hint `Pick a day up to
   today.`).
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
   - form (dataset): the repeat button (secondary) fills the form from the
     last session's first row, and its words say which: `Same as
     {Thursday}` (that session had one row), `Same as {Thursday}’s {Squat}`
     (several rows: the first row's naming field, its text or choice), or
     `Same as {Thursday}’s first row` (several, and that field is empty);
     `{Thursday}` is the weekday of the session's date. One control per field
     (toggle → checkbox; text → field with `required` note; choice/rating →
     segmented picks ≤6, else a menu with `Not set`; numbers → decimal field
     with unit), missing required → `Fill in {Reps and Weight} to log this
     row.`, photos (new rows only; §8.3) or, in a space,
     `Journal.spacePhotosWords(space)`: `Photos can’t go in your private
     space yet.`, in a group this app made `Photos can’t go in a private
     group yet.`, in an Open Social group `Photos can’t go in a group yet.`
   - session (time): `Start` and `End` time pickers (minute steps), the
     duration line `{1h 06m}` (`0m`) + ` · past midnight, so it counts on the
     day it started`, category picks (tap again to clear). Seed: the session
     being edited, else the last half hour.
   - match (game): `Result` picks `Won` / `Lost` / `Drew` (when the game has
     a result), `Against` (optional; versus), `Your score` / `Their score`.
3. `Note` field (not for journals or matches), placeholder by kind: session
   `What was it?`, amount/form `How did it go?`, else `Anything to add?`, max
   3000; described by the privacy line.
4. The one privacy line (`privacyFor`): `{Run} is public, so this {entry and
   its note | entry | entry and its photos | match} will be too.` / `{Name} is
   off your profile, so this {entry} is too. It can still be looked up.`; in
   a space (`privacyFor(t, what, group:)`, `group` the spaces store's row;
   `{entry}` the first word of what it writes): your own `{Name} is in your
   private space, so only you can ask for this {entry}.`; an app-made group
   `{Name} is in a private group, so only its members can ask for this
   {entry}.`; a hosted group `{Name} is in a group, so only the people its
   admins let in can ask for this {entry}.`; a hosted group opened to
   anyone `{Name}’s group is open to anyone, so anyone can read this {entry
   and its note}.`; each in a space + the not-encrypted sentence.
   **Closed**: on a tracker whose group is closed to you
   (`SpacesView.closedLockOf(t)`), the sheet's refusal is the lock line,
   drawn by 00 §4.3's `ClosedLockLine` (`Shared/HeldLines.swift`, file 12
   §7.4), and it writes nothing; the picker (`+ Log`) leaves such
   trackers out (`loggableTrackers` minus the closed ones). A picker whose
   only live trackers are closed falls into the `itself` words (`Your
   trackers log themselves, …`), which is not why: still so on the web
   (§15 row 18); port it as the web does until the owner says.
5. Error line (alert icon): the thrown message or `That did not save. Try
   again.`

Foot: `Cancel` and the primary in the label solid (`logLabel`): `Log {5.9
km}`, `Set to {6 glasses}` (a set over an existing day), `Log {Good}`, `Log
done` / `Log not done`, `Log {45m}`, `Log the match`, `Log the row` / `Save
the row`, `Log it`; `Save …` when editing; busy `Saving`; disabled until it
can save (`canSave` rules: a rating or yes/no picked; an amount finite (ADD
needs > 0); a journal under four photos; a form with a field; a match with a
result or a score; a session with a span or an untouched edit).

Writes and their toasts (success, 2.5 s, then close):

| Kind | Call | Toast |
|---|---|---|
| amount/count | `numberWrite(plan, date, real, note)` → `logNumber(op: add|set)` or `editDay` (SET over an existing day) | `Logged {5.9 km} of {Run}` / `Saved …` (the label's figure, also after `Set to`) |
| rating | same (set) | `Logged {Good} for {Mood}` / `Saved …` |
| yes/no | same (set 1/0) | `{Name} done` / `{Name} logged as not done` |
| (all four number kinds) | | plus `, {Saturday 17 October}` (`longDay`) when the day isn't today |
| journal | photos up first (NET), then `addListEntry` / `editListEntry` (images kept/removed/added) | `Added to {Name}` / `Saved the entry` |
| form | `images.upload()` then `addRow` / `editRow` | `Logged {Name}` / `Saved the row` |
| session | `addTimeEntry(sessionTimes(date, start, end))` / `editTimeEntry` (times only when touched) | `Logged {45m} of {Name}` / `Saved the session` |
| match | `logGameSession(t, { rounds, opponent, result, date })` | `Logged a match of {Name}` |

**The sum-goal rule** (decided by the owner, 2026-10-20; 00 §8 I-37): outside
a check-in (this sheet, a tracker's page and its quick picks) an amount logs
an event, so a sum goal ADDS it to the day (`This adds to it.`); the check-in's
amount card always writes the day's total (spec §5, "the day's total, never a
delta"). Port both behaviours exactly; keep the rule in one TrackerKit
function (`AmountPlan`, with `presetWrite` following it), as the web does in
`utils/trackerPageLog.js`.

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
  them.` / space `Photos can’t go in your private space yet.` (`Photos can’t
  go in a private group yet.` in a group this app made, `Photos can’t go in
  a group yet.` in an Open Social group). Over-picking toasts
  `Up to 4 images {an entry|a row}.`; an upload attempted offline throws
  `Images need a connection. Remove them or reconnect.`
- Images are prepared on device before `uploadBlob` (NET) by `ImagePrep`,
  the port of `images.js#prepareImage` (file 05 §2.25): metadata is always
  stripped; a file of at most 950,000 bytes that is a PNG with no metadata,
  or a GIF that still reads once cleaned (`keepsOriginal`,
  `gifWithoutMetadata`), keeps its format; anything else is redrawn, long
  edge at most 2048, as PNG first for a PNG, WebP or GIF, then as JPEG, to
  fit 950,000 bytes.

---

## 9. First run (`screens/onboarding/*`, D0a, D0b)

Shown by the gate (`.onboarding`) as the whole window, or replayed from
Settings / the empty Trackers state (`OnboardingStore.open()`); it latches
itself open on appear so the gate can't swap it out while seeding.
`FirstRunModel` (app) holds every answer so Back/Next never lose anything.

Steps: `ideas` → `you` (shown when you have no custom profile, or there is a
pending invite, or it was already visited) → `setup`. Count `{i} of {n}`.

Chrome:

- Phone: a top row with the brand mark (step 1) or `‹ Back`, then the sync
  pill while it has words (§2.6), and on the right `1 of 3` and `Skip`
  (accessibility `Skip setting up. You can do it later from Settings`; busy
  while skipping). The pill sits in the row so it never pushes the title
  down; when the row can't hold it (a long count of changes, large Dynamic
  Type) it takes a line of its own under the row (`ViewThatFits`, the web's
  `useSyncFit`). A fixed bottom foot (rule on top).
- iPad: the light `FocusBar` (`Skip` + `Esc`, title `Welcome`, `1 of 3`)
  and the sync line centred under it, over one centred surface panel on the
  canvas, the foot at the panel's bottom; Back in the foot as an outline
  button.
- Window title (Stage Manager / accessibility): `Welcome · [App name]`.
- Each new step scrolls to top and moves VoiceOver focus to its title.
- The steps swap inside this one view with 10 §5.5's
  `AnyTransition.flowStep(_:)` (forward, and mirrored for Back; at once under
  Reduce Motion), the web's `stepTransition`; the top row and the foot change
  their words in place.

### 9.1 Step 1, ideas (D0a)

- Title `What would you like to keep track of?`, lede `Pick a few to start.
  You can change any of it later.`
- Chips (`ChipToggle`, multi-select, `.isToggle`): `Running`, `Water`,
  `Mood`, `Reading`, `Sleep`, `Meditation`, `Workouts`, `Steps`, `Weight`,
  `Journal`, `Stretching`, `Gardening`, `Guitar practice`, `Coffee`,
  `Bluesky posts` (note `counts itself`), plus any typed ones. On a replay,
  ideas already tracked are disabled with the note `tracking`.
- `Something else? Type it` field (plus glyph, max 64, submit label
  `.done`) with an `Add` button while it has text: words naming an idea on
  the page press that chip; words for something already tracked say `You
  already track {Water}.`; else a new yes/no idea named with the first
  letter capitalised.
- `More ideas` disclosure (meta `by interest`): one group per persona
  (`ideaGroups`), each a heading and chips.
- Foot: a status line, always present and empty until Next is pressed with
  nothing picked, then `Pick one or more to go on, or skip for now.`
  (announced when the words arrive); the count `4 picked` / `Nothing picked
  yet` (status); `Next`. Next also adds what is still typed in the field.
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
  lines, max 256). Edit profile now uses the same words (`picture`, `About
  you`; 00 §8 I-35, 13).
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
  stays on Trackers.`
- When either is on: `Anyone can look up when you checked in and what you
  said no to, but the times stay on this device.`
- With picks: `Who can see each one` (h2), `Public puts it on your profile,
  like a Bluesky post. Off your profile keeps it out of the feed here, but
  it’s still public data, like an unlisted link.`; one row per pick: a
  label swatch, the name (+ `Suggested for mood` / `Suggested for weight` for
  sensitive ones), a menu `Public` / `Off your profile` (accessibility
  `{Running}: who can see it`). Sensitive ideas start off your profile; the
  rest follow `preferences.defaultVisibility` (absent → off your profile).
  No "How your data works" disclosure here (the web dropped it, 00 §8 I-36):
  the sentence above says the same two facts (one fact, one place), and the
  landing's "New trackers start here" could disagree with these picks on a
  replay whose default is Public.
- Foot: with a check-in planned, `Not now` (secondary, busy `Setting up`) and
  the primary `First check-in` with a sub line `{4 questions}, about a
  minute` (`firstCheckin`: morning before noon, else evening); without one,
  `Done`.

### 9.4 Finishing and skipping

Finish (`First check-in`, `Not now`, `Done`), in order: the profile
(`commitOnboardingProfile`: nothing for Use Bluesky; only typed fields for
Start fresh; avatar upload NET best-effort; Import copies the Bluesky avatar
and banner refs); the trackers (`seedOnboarding` one at a time through the New
tracker producer, `seedItemsFor`, with the question as `prompt` and the
chosen visibility; never twice on a retry); the check-ins (`checkinWrites`:
create Evening/Morning `times` check-ins with `count: 1`, or extend an
existing one with the new trackers) and this device's times
(`deviceTimesWrite`), rescheduling an existing reminder; then
`completeOnboarding()` and open the first check-in (cover) or Home. **A
first run that opened on a shared link** (signed in from a public page or a
deep link, so the router kept that address, `returnPathFor` form; 03 §2.5)
ends on that address instead of Home, and `First check-in` opens the
check-in cover over it, so leaving the check-in lands there. The address is
taken when first run opens, and only for an account that looks new
(`looksFirstRun`); a replay ends on Home, as before.
Failure: toast `Couldn’t finish setting up. Your picks are still here, so try
again.` (error) and stay.

Skip (any step; Esc on iPad): with nothing to lose, `completeOnboarding()` at
once; else a confirmation `Skip setting up?` / `Your picks won’t be saved.
You can set up later from Settings.` with `Keep going` / `Skip`.

Everything is offline-first except the Bluesky probe and a picked picture.

---

## 10. The landing (`screens/landing/*`, signed out at `/`)

The signed-out root (`NavigationStack`), title (window) `[App name] · Check
in once or twice a day`. The page explains the app by showing it: one board
(recut in the web's P7.5), the headline its first tile, then a sample week's
tiles drawn by the real tile model, a challenge's standings, and one section
of words on how your data works. TrackerKit `LandingModel.model(now)` (port
of `utils/landingModel.js#landingModel`) returns `{ moment, sample, tiles,
challenge }`: the sample week (`LandingSample.buildLandingWeek`, the store's
own record shapes) drawn at `landingMoment(now)`, the Sunday evening on or
before now (20:20), so a visitor on any day sees a whole week; `tiles` are
`LANDING_TILES` in order (`Run`, `Water`, `Stretch`, `Mood`, `Reading`,
`Kitchen reno`, `Weight`, `Garden log`: one of each way of keeping track)
run through the board's own `tileModel` (12), a trend tile also given a
`metaShort`, its meta without the trailing ` this month`, which iPad draws;
`challenge` is `LANDING_CHALLENGE`.
Recompute only when the sample's week changes.

### 10.1 Layout

1. Top row: the brand (`[App name]`), decorative; on iPad the way in at its
   trailing end, quiet (`Create an account` text + `Sign in` outline,
   small), so the headline's Sign in stays the one solid button.
2. An OAuth error (from a failed sign-in) in plain words with the alert icon
   (`signInErrorWords(auth.authError)`: the landing passes the code alone,
   `Landing.jsx:134`; the sign-in passes its description too, §11.1),
   announced.
3. **The board**, one grid (two columns on a phone, four on iPad):
   - **The headline tile** on the check-in ink (`--checkin`, dark surface):
     `h1` `Check in once or twice a day. Track anything.`, then on iPad the
     way in on the ink (`Create an account` secondary + `Sign in` on-dark),
     and the small line `Sign in with Bluesky, or any account on the AT
     Protocol.`
   - A heading `A sample week` (h2, accessibility only), then the sample
     tiles (`SampleTile`, drawn as the board draws a tile, with nothing to
     open: the label colour, the name, the off-profile mark, the meta, the
     figure, its chart): all eight on iPad, the first six on a phone
     (`PHONE_TILES`). On a phone a bars or line tile spans both columns (the
     bars as a row tile), the rest are half width, using the model's compact
     reading where it has one and no meta.
   - **The challenge card** (`Card`, heading level 3): `Autumn kilometres`,
     meta `Public challenge · 13 days left`, `Standings` (label `Autumn
     kilometres standings`, unit `km`, brick): `Jonas Berg` 58.3, `Mira
     Okafor` 52.0, `You` 47.6 (your row marked); the line `4.4 km to 2nd.
     Tonight’s run counts.` On iPad it takes the board's last two-by-two,
     beside the last two tiles; on a phone it follows the six tiles.
4. Under the board: tag `Sample` + `Someone’s week, on a Sunday evening.`
5. **How your data works** (h2): `Your account lives on a host you choose:
   Bluesky runs one, so do others, and you can run your own. Every tracker
   and every entry is a record in that account, readable by any app on the AT
   Protocol, and it moves with you if you change hosts.` + `DataLevelsView`
   (§10.2).
6. Phone: a sticky bottom foot holding the way in, `Create an account`
   (secondary) + `Sign in` (primary), in equal halves.

**`from`:** a visitor sent here from a deep link's sign-in (`What is [App
name]?`, §11.1) keeps that address (`returnPathFor(from)`); every `Sign in`
and `Create an account` here carries it on, so signing in still returns to
the link. With none it is `/`.

### 10.2 `DataLevelsView` (the landing's)

A definition list of three cards (stacked on a phone; three in a row on
iPad), the three visibility words of spec §7:

| Icon | Word | Text |
|---|---|---|
| globe | `Public` | `On your profile and in friends’ feeds, like a Bluesky post.` |
| eye-slash | `Off your profile` | `Kept off feeds and your profile here. The record can still be looked up, like an unlisted link. New trackers start here.` |
| lock | `A private space` | `Only the people in it can ask for it. Spaces are new, so you may not be able to make one yet.` + `SpaceCopy.notEncrypted` |

It is the landing's alone (first run no longer folds it in, §9.3) and always
draws all three cards: a visitor's account may not get spaces yet, and the
landing can't know, so the space card says so rather than promise one (00 §8
I-36). "New trackers start here." is the new-account default (D-6), true for
whoever reads the landing.

---

## 11. Sign in and create an account (`screens/auth/*`)

`AuthFrame`: one centred column (max ~440 pt), the way back at the top, the
brand, `h1` title + lede, the content. Window title `{Title} · [App name]`.
Headings at the 22 pt inset on phone (p618 alignment fix).

Auth on iOS: `AuthModel` (TrackerKit; 03's `AuthSession`) drives the BFF
OAuth with `ASWebAuthenticationSession` (the callback URL
`AppConfig.oauthCallbackURL`, 00 §7 C-15), storing the BFF session token in
the Keychain; `isReady`, `isAuthenticated`, `session`, `authError` (a
failed sign-in's code), `authErrorDescription` (its description, only
beside a code), `offline`, `needsSignIn`, `signInReason` as in data-map
§1.1. A cancelled web session maps to `access_denied` → `Sign-in was
cancelled. Try again when you’re ready.` `hadSession` is a UserDefaults
flag. `TrackerApp` calls `auth.start()` once at launch (03 §3.4): it
watches the client and runs the early sign-in, so a device signed in before
paints from its snapshot as signed in while `/oauth/session` answers, with
the stores' loads held until it does (§2.11).

**A sign-in completes only as the result of the authentication session the
app itself started (required; the web's sign-in nonce, 2614341).**
`auth.login(_:returnTo:)` starts one `ASWebAuthenticationSession` for one
sign-in attempt, and only the URL that session's completion handler hands
back, for that attempt, while it is still the attempt in flight, completes
it, at most once (03 §2.5). No other URL the app receives (§1.3) can sign
it in, and nothing in the app target can hand one to `AuthModel`: on the web
a link carrying someone's `?session=&did=` signed its visitor into that
account until P6.19, and the native rule is what stops the same thing
here. `returnTo` (the page to land on, `returnPathFor` form) is held in
memory across the sheet (03 §3.4: `AuthSession` keeps it beside the attempt
and the router takes it, `takeReturnTo()`, once the sign-in completes);
nothing round-trips through the callback.

### 11.1 Sign in (`/sign-in`, or any other address while signed out)

Shown at `/sign-in` and at every signed-out address that isn't the
landing, Create an account or a public page (`signedOutView`, §2.1).
**Where it returns** (`returnTo`): at `/sign-in`, the page that sent it
there (`returnPathFor(start.from)`: a public page's bar, the landing,
Create an account; `/` with none); on any other address, that address with
its query (`returnPathFor(path + query)`; a group's page is
`/friends/groups?group=…`).

- Top: at `/sign-in`, `‹ Back` (the system back button when pushed; else
  to the landing); on any other address, where there is nothing to go back
  to, a `What is [App name]?` text button (small) → the landing carrying
  `from: returnTo`, which the landing hands back to its Sign in and Create
  an account, so signing in still returns to the link.
- Title `Sign in`, lede `Use your Bluesky account, or any account on the AT
  Protocol.`
- Errors (alert icon, announced): the OAuth error words; offline `You’re
  offline. Signing in needs a connection.` (said politely when it first
  shows, then as an alert again on each press; a press offline stays on the
  page).
- **HandleField**: label `Your handle`, placeholder `you.bsky.social`,
  `.textContentType(.username)`, no autocapitalisation or autocorrection,
  submit label `.go`; suggestions after 2 characters (220 ms debounce, a
  late answer to an older query dropped;
  `app.bsky.actor.searchActorsTypeahead?q=&limit=6`, an **unauthenticated
  GET to the public Bluesky AppView** (`AppViewService` base URL,
  user-configurable, never a PDS: nobody is signed in yet), any error → no
  suggestions) in a list `Suggested handles` under the field (avatar,
  display name, `@handle`); picking fills the handle and keeps focus, and no
  list shows for the picked words until the next keystroke.
  Announce `{n} suggestion(s). Use the arrow keys to pick one.` (400 ms
  after the results land) / `{handle} picked`. Hardware ↓/↑/Return/Esc
  navigate as the web combobox.
- Validation on submit, said under the field as its error and cleared on
  the next keystroke: empty → `NO_HANDLE` = `Type your handle, like
  alex.bsky.social.`; `handleProblem`: `A handle has no spaces. It looks
  like alex.bsky.social.`; `A handle is letters, numbers, dots and dashes,
  like alex.bsky.social.`; `Use your full handle, like alex.bsky.social.` (a
  DID or `https://` host passes). Pressed from elsewhere, the words are set
  first and focus then moves to the field (so they are read as its
  description); submitted from the field (Return), focus stays and the
  words are announced, again on each press.
- `Sign in` (primary; busy `Taking you to your account`) →
  `auth.login(cleanHandle(handle), returnTo:)` (lowercased, no `@`), the
  only way this screen completes a sign-in. A cancelled or failed sheet
  unlocks the button. A callback URL that `completeSignIn` drops (not this
  attempt's) sets no `authError`, so the screen just returns to idle: the
  button unlocked, no words.
- `New to the AT Protocol?` + `Create an account` (secondary) →
  `/create-account` carrying `from: returnTo`.
- Privacy line: `What you log is saved to your own account, where anyone can
  look it up. New trackers start off your profile.`

Error words (`signInErrorWords`): `Sign-in was cancelled. Try again when
you’re ready.` · `That sign-in link has expired or was already used. Sign in
again.` · `Your account’s host isn’t answering right now. Try again in a
moment.` · `Sign-in isn’t set up on this copy of the app yet.` · `Couldn’t
sign you in. Try again.`

`signInErrorWords(code, description)` takes the failed sign-in's code and,
beside it, its description (`authWords.js#signInErrorWords(raw,
description)`): the screen passes `auth.authError` and
`auth.authErrorDescription` (03 §3.4; the callback's `error` is a code such
as `access_denied`, `expired`, `invalid_scope` or `server_error`, and
`error_description` the host's or the backend's words). The mapping: both
trimmed and empty → no words; else the rules below are tried against the
code, then against the description, and the first that matches gives the
words; nothing matches → the generic sentence. Port the regexes exactly,
case-insensitive except the last:

| Regex | Words |
|---|---|
| `access_denied\|denied\|reject\|cancel` (i) | cancelled |
| `expired\|already used\|unknown authorization session\|invalid_grant` (i) | expired |
| `temporarily_unavailable\|unavailable\|timed? ?out\|timeout\|ECONN\|fetch failed\|network` (i) | host not answering |
| `VITE_BACKEND_URL` (case-sensitive; natively: the BFF base URL is missing from Info.plist) | not set up |

Verified vectors (node, 2026-11-01): `access_denied` → cancelled ·
`invalid_grant` → expired · `fetch failed` → host not answering · `boom` →
generic · (`server_error`, `Timed out`) → host not answering ·
(`server_error`, nil) → generic · (nil, `User denied`) → cancelled ·
(`''`, `x`) → generic.
`handleProblem` vectors: `alex bsky` → no spaces · `al_ex.bsky` → letters,
numbers, dots and dashes · `alex` → full handle · `@Alex.Bsky.Social`,
`did:plc:x`, `https://pds.x` → no problem. `cleanHandle` trims, drops one
leading `@` and lower-cases.

`returnPathFor(path)` (port of `authWords.js#returnPathFor`; `path` is a
pathname with its query): `/` for anything not starting with a single `/`;
otherwise resolve it as a URL against a placeholder origin (dot segments
resolve), `/` again when the resolved path no longer starts with a single
`/` or is `/sign-in` or `/create-account` (a trailing slash allowed); drop
the trip's query params `ref`, `session`, `did`, `signin`, `error` and
`error_description` (`authWords.js` `TRIP_PARAMS`); drop the hash; return
path + query. **Parity trap:** deleting from
`URLSearchParams` re-serializes the whole query as
`application/x-www-form-urlencoded` (space → `+`, every byte but ASCII
alphanumerics and `*-._` percent-encoded, a bare key gains `=`), and the
path is percent-encoded as a URL path; `URLComponents` does neither, so
port the WHATWG serializer. Verified (node, `origin/main`):
`/friends/groups?group=at://did:plc:a/x&ref=alice` →
`/friends/groups?group=at%3A%2F%2Fdid%3Aplc%3Aa%2Fx` ·
`/x?session=s&did=d&signin=n&error=e&k=1` → `/x?k=1` ·
`/x?error_description=a` → `/x` · `/profile/a/../b` →
`/profile/b` · `//evil.com`, `/.//host`, `https://x.test/a`, `/sign-in/`,
`/create-account`, nil → `/` · `/a b?q=1 2#h` → `/a%20b?q=1+2` ·
`/x?k=a%20b` → `/x?k=a+b` · `/x?a` → `/x?a=` · `/x?` → `/x` · `/x?ref=me` →
`/x`.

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

  Each row: the name, the region as its subtitle, the value `Recommended`
  (Bluesky) or, while it redirects, `Redirecting`. Accessibility `Create an
  account on {Bluesky}, {United States}{, recommended | , redirecting}`
  (the value word lower-cased, so a row on its way is heard as
  redirecting); tapping one locks the rest (one press at a time) →
  `auth.login(host.host, returnTo: from)` where `from` is
  `returnPathFor(start.from)` (the landing, the sign-in and a public page's
  bar pass it; `/` with none). The rows unlock if the sheet fails to start
  or is cancelled.
- `‹ Back` pops when pushed, else goes to `from`.
- Errors: when `signInErrorWords(message)` is the generic sentence, `Couldn’t
  reach that host. Try again, or pick another.`, else the mapped words;
  offline `You’re offline. Making an account needs a
  connection.` (said once, then again as an alert on each press).
- `You choose a handle and a password on the host’s own page, then come back
  here signed in. The same account works in Bluesky and other AT Protocol
  apps.`
- `Already have an account?` + `Sign in` (secondary) → `/sign-in` carrying
  `from`, always (a public page draws itself at its own address, not the
  sign-in, so the way back never loops between the two pages).

---

## 12. Not found (`screens/notfound`)

Pushed for an unknown deep link: title `Page not found`; `Empty` `Nothing
lives at this address` / `The link may be old, or the page may have moved.`
+ `Go to Home` (small) → Home tab root.

## 13. Shared: `TrackerGlyph` (`screens/shared/TrackerGlyph.jsx`)

`TrackerGlyph(tracker:, kind:, name:, size: 20)`: the DesignSystem icon named
by TrackerKit `glyphNameFor(tracker, kind:)` (its emoji, a word in its name,
how it is logged, its substrate; fallback `amount`). Always decorative
(`.accessibilityHidden(true)`); the row beside it carries the name. Used in
every row, card and sheet in this slice.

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
| HealthKit hooks | check-in amount card and log sheet | a Health-linked tracker reads like a connected one (`automatic`, not asked); an amount card may show a pick `From Health: {71.4 kg}`; owned by the HealthKit file |
| Haptics | one-tap writes, celebration | `sensoryFeedback`, respects `preferences.haptics` |
| `PhotosPicker` | journal, profile picture | |

---

## 15. Known issues from the P6.18 findings list (`docs/design/p618-findings.md`, retired in `c80354c`), and where they stand

The web fixed most of these in P6.18 and P6.19 (#158, #159). The screen
sections above now specify the web's fix; port from those sections, not
from this list.

| # | Finding | Web on `origin/main` | Port |
|---|---|---|---|
| 1 | Home rail gap line ignores ties and lower-is-better boards | fixed: `rankLine` over `groups.gapWords` | §3.8 |
| 2 | Log sheet: focus lost after picking a tracker | fixed: focus moves into the step | §8.1 |
| 3 | Check-in: focus not on the screen after the occurrence opens | fixed: one screen for every phase, so focus stays | §4.2, §4.8 |
| 4 | `remindsHere` trusts a stale device flag | fixed: `remindsHere(checkin, device, live)` | §3.4, §7.4 (natively: authorization and scheduled requests) |
| 5 | Summary race row picks the first participation | fixed: `useJoinedChallenge(now, trackers:)` | §5 |
| 6 | A failed first load leaves the log picker, the check-in and the summary on skeletons | fixed: `unloaded`/`unread` states, the picker's reasons, `LoadRetry` | §4.2, §5, §8.1, §2.10 |
| 7 | Home offline "haven't loaded" shown for a loaded empty account | fixed: `loadedBefore` | §3.3 |
| 8 | Challenge rail: offline words, re-read on reconnect, loading state | fixed | §3.8 |
| 9 | Log picker's empty state when every tracker is archived | fixed | §8.1 |
| 10 | Check-ins list stuck in ordering with one row | fixed | §6 |
| 11 | Friends card and strip: no failed-read branch | fixed: `FRIENDS_FAILED`, Try again on the card | §3.6 |
| 12 | Log form `Same as Thursday` fills only the first row | fixed by naming the row it fills | §8.2 |
| 13 | `Let … check-in go` breaks at the hyphen | fixed: a word joiner after each hyphen | §3.4 |
| 14 | Sidebar next-check-in text vs Home's hero within the hour | fixed: both ask `dueSoon` | §2.3 |
| 15 | Ledger row targets below 44 pt | kept at 37 px on the web (owner, spec.md §10 item 12) | iOS keeps 44 pt rows (00 §8 I-30) |
| 16 | First run: sync pill placement; the DataLevels space card and "New trackers start here."; profile field words | fixed: pill in the top row, no disclosure in first run, the same words as Edit profile | §9, §10.2 (00 §8 I-35, I-36) |
| 17 | Sign in: the deep link lost through "What is [App name]?" | fixed: the landing keeps `from` | §10.1, §11.1 |
| 18 | Log picker with only trackers in groups closed to you says they log themselves (`pickerEmpty` reaches `itself`) | found in the spaces pass (2026-11-01); still so on the web | §8.1; port as the web until the owner words it |

---

## 16. Logic that belongs in TrackerKit (pure, unit-testable)

Ports of the pure modules this slice calls; each takes `now`/locale as
arguments, no UI, no store access (the store passes its slices). Mirror the
web's check scripts as XCTest/Swift Testing suites (`check-home`,
`check-checkin`, `check-checkin-flow`, `check-checkin-setup`,
`check-reminders`, `check-welcome`, `check-shell`, `check-sharing`).

| TrackerKit type | Ports | Used by |
|---|---|---|
| `GatePhase` (`of`, `awaitingFirstLoad`, `signedOutView`, `bootChrome`, `flowBootShape`), `Onboarding.needsOnboarding/looksFirstRun` | `app/gate.js`, `utils/onboarding.js` | AppRootView, BootView |
| `SyncWords` (`text`, `shown`, `connection`) | `app/syncWords.js` | SyncStatusView |
| `Paths`, `RouteParser` (`recordTarget`, `tabForPath`, `isMe`, `recordKind`, `publicPageOf`, `flowOf`, the `CALLBACK_PARAMS` strip, legacy redirects), `Permalinks` | `app/nav.js`, `utils/permalinks.js` | AppRouter, deep links, share links, the gate |
| `OverlayQueue` (`holdsCompose`, open/held/release) | `app/overlays.js` | OverlayCenter |
| `ToastCenter` (`actionTTL`, `hold`, `isShowing`), `CelebrationCenter` (hold counter, pending, `retract`), `LoadErrorCards` (02 §3.8) | `state/toastStore.js`, `state/celebrationStore.js`, `state/loadErrorStore.js` | everywhere |
| `StateToastRule` | `effects/useStateToast.js` | prompts |
| `Completions` (`snapshot`, `events`, `title`), `LevelClaim` (adopt/raise rule) | `utils/completions.js`, `effects/LevelWatcher.jsx` | effects |
| `KeyboardRules` (`isCharacterKey`, gating) | `app/keyboard.js` | ShortcutLayer |
| `Theme` (`resolve`, choices) | `app/theme.js` | ThemeController |
| `HomeModel` (`homeCheckins`, `describe`, `soFarToday`, `todayTrackers`, `steadySplit`, `rowReading`, `trackerSubtitle`, `newWeekReadings`, `weekLedger`, `weekFigure`, `visibilitySentence`, `spaceSentence`, `friendsToday`, `friendsQuiet`, `FRIENDS_FAILED`, `friendsCountText`, `pickChallenge`, `rankLine`→`gapWords`, `daysFmt`, `dueSoon`, `whenAsked`, `greetingFor`, `dateLine`, `partOfDay`, `timeWords`, `streakText`, `randomStretch`, `remindsHere`, `listWords`, `lastFinishedRkey`) | `utils/homeModel.js`, `utils/homeLetGo.js` | Home |
| `NextCheckin.summary` | `hooks/useNextCheckin.js#nextCheckinSummary` | sidebar, widget, Siri |
| `OneTap.action(for:entries:running:)` | `utils/oneTap.js` | Home, Trackers |
| `ClockWords` (`elapsedSeconds`, `formatElapsed` (`m:ss`, `h:mm:ss` from an hour; floors, negatives → 0; lives in `ui/ClockFace.jsx`), `formatDuration` (`42m`), `formatDurationPadded` (`1h 06m`, `42m`, `1h`, `0m` for 0, `42s` under a minute; verified with node)) | `utils/clock.js`, `utils/duration.js`, `ui/ClockFace.jsx` | clock strip, cards (`useArmedClock` is unused on the web: no port) |
| `CheckinModel` (occurrences, states, queue, progress, streak, catch-up, rank, slot progress, start target, seeded random) | `utils/checkin.js` | all check-in UI, reminders |
| `CheckinFlow` words and decisions (`cardKindFor`, `questionFor`, `noLabelFor`, `hintFor`, `keysLine`, `footHintFor`, `dayWord`, `sameAsTitle`, `queueTitle`, `occurrenceEntries`, `clockOnCard`, `sessionTimesFor`, `amountPicks`, `countPicks`, `amountStart`, `cardMeta`, `weekSeries`, `ratingWeekNote`, `lastNoteBefore`, `noteTitle`, `answerReading`, `sequenceFor`, `resolveOccurrence`, `summaryOccurrence`, `summaryLine`, `streakWords`, `privacySentence`, `laterWords`, `raceRank`, `raceTitle`, `challengePeriodWords`, `rowChanges`, `sessionRows`, `rowDetail`, `lastSessionBefore`) | `utils/checkinFlow.js`, `utils/checkinFlowMerge.js` | check-in, summary |
| `CheckinFlowEngine` (the state machine of `useCheckinFlow`: phases, sequence/head/current, answer/skip/later/undo/back/next/show, undo plans, linking, finishing) with an effects protocol the app implements against the store | `hooks/useCheckinFlow.js` | CheckinSession |
| `CheckinSetupDraft` (`draftFrom`, `scheduleFromDraft`, `deviceFromDraft`, `validateDraft`, `isDirty`, `promptChanges`, `addTimeSlot`, `removeTimeSlot`, `timesNote`, `trackerChoices`, `orderRows`, `toggleIn`, `moveIn`, `movedWords`, `scheduleWords`, `checkinRow`, `pauseState`, `untilWords`, `suggestName`, `suggestTime`, `SETUP_KINDS`, `PRIVACY_LINE`, limits) | `utils/checkinSetup.js`, `hooks/useCheckinSetup.js` (status logic) | Checkins, setup |
| `CheckinDevice` (times, window, remind per check-in; Later; Let go; keyboard shortcuts; keyed by DID in UserDefaults) | `state/checkinDevice.js` | everywhere |
| `ReminderRow`, `ReminderEligibility`, `LocalReminderPlanner` (moments for N days, identifiers, pause handling, 64-request budget) | `utils/reminders.js` (+ native) | setup, scheduler |
| `TrackerPageLog` (`logKindOf`, `refusalFor`, `loggableTrackers`, `logDateFor`, `dayChoiceFor`, `amountPlan`, `numberWrite`, `presetWrite`, `logLabel`, `sheetHeading`, `privacyFor`, `longDay`) | `utils/trackerPageLog.js` | log sheet |
| `Journal` (limits, `composerBlocker`, `choiceOptions`, `photoLabel`, `imagesForEdit`, `savedWords`, `SPACE_PHOTOS`), `TimeEntry` (`parseMin`, `fmtMin`, `seedFor`, `spanMinutes`, `crossesMidnight`, `timeLocked`, `sessionTimes`, `categoryOptions`), `ImagePrep` | `utils/journal.js`, `utils/timeEntry.js`, `utils/images.js` | log sheet |
| `FirstRun` (`planCheckins`, `joinSentence`, `seedItemsFor`, `checkinWrites`, `firstCheckin`, `plannedCounts`, `startTimes`, `deviceTimesWrite`, `alreadyTracking`, `startVisibility`, `pickedWords`), `FirstRunIdeas` (`IDEAS`, `ideaGroups`, `customIdea`, `findIdea`, `ideaIndex`), `FirstRunProfile` (`probe` result type, `profileWrite`, `inviterName`) | `utils/firstRun*.js` | first run |
| `LandingSample` (`buildLandingWeek`, `landingMoment`), `LandingModel` (`model`, `LANDING_TILES`, `LANDING_CHALLENGE`) | `utils/landingSample.js`, `utils/landingModel.js` | landing |
| `AuthWords` (`signInErrorWords`, `returnPathFor`, `cleanHandle`, `handleProblem`, `NO_HANDLE`), `PDSHosts` | `screens/auth/authWords.js`, `config/pdsHosts.js` | auth, `PublicBar`, `PublicBack`, first run |
| `ShareCompose` (`isComposable`, `namesSpace`, `draftBudget`, `budgetWords`, `mentionWords`, `overWords`, `composeBlocker`, `blockerAnnouncement`, `offProfileName`, `composerPrivacy`, `firstRunLine`, `notNowWords`, `copiedWords`, `draftChanged`, `bskyPostUrl`), `RichText.postBudget` | `utils/shareCompose.js`, `utils/richtext.js` | composer |
| `TrackerGlyph.name(for:kind:)`, `Labels.colorId(of:)` | `utils/trackerGlyph.js`, `utils/labels.js` | every row |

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

### 2026-10-31: refresh against `origin/main` (efc5032)

Written from the web at 80b1978 (2026-10-19); re-checked against
`origin/main` at efc5032 (P6.18's states, P6.19's public pages and sign-in
nonce, P7.1 to P7.5). Every quoted string was read from the source on
`origin/main` with `git show`; the gate, `publicPageOf`, `flowOf`,
`tabForPath` and `returnPathFor` vectors were run with node against that
tree (extracted with `git archive` into the scratchpad, with the repo's
installed packages; nothing written to the repo).

Changed:

1. §2.1 the gate: the signed-out row follows `signedOutView` (landing,
   Create an account, a public page, else the sign-in); the booting rows
   follow `bootChrome` and `flowBootShape` (a flow's address boots as the
   flow; the shell once `onboardedAt` is known); `BootView` takes the
   address's shape per place (`shapeOf`) instead of one generic skeleton,
   and the offline view shows the pill only for changes still to sync.
2. §1.3, §11: a sign-in completes only from the URL the app's own
   `ASWebAuthenticationSession` hands back for that attempt, once; any other
   callback-shaped URL is dropped unread and the trip's params are stripped
   before routing (the web's sign-in nonce, 2614341; 00 §7 C-15, 03 §2.5).
3. New §2.15, the signed-out public pages (D-22, I-3 now follows the web):
   the flag, `PublicShell` and `PublicBar`, `PublicBack`, moving on from a
   public page, nothing writes, booting. §2.8 overlays refused signed out;
   §2.6 the pill draws nothing signed out; §2.14 "Your changes are kept"
   only for someone who can have changes.
4. §2.2 `flowOf`, `publicPageOf` and `signedOutView` with verified vectors;
   `tabForPath`'s undecodable actor → friends. §1.2 notes `isPushed`.
5. §2.3 the sidebar's next check-in asks `dueSoon`, as the hero does.
6. §2.6 the in-page pill draws the online words only once `waited` (3 s).
7. §2.10 toasts: `actionTTL` (8 s), holding while focus or the pointer is
   inside, focus handed back when one goes, the check-in's top placement and
   staying toasts pushing the card down, room at the foot, the `Messages`
   label; SignInPrompt's offline words; LoadErrorPrompt's offline words and
   its stand-aside rules; new `LoadRetry` (useLoadRetry).
8. §2.11 GoalWatcher retracts a completion taken back; Celebration takes
   its toast down.
9. §3.2, §3.3 Home: the rail only once settled; the failed-load card's
   offline words; `loadedBefore`; the archived text.
10. §3.4 the let-go toast's word joiner (U+2060); reminder words need
    `remindersLive`.
11. §3.6 `friendsQuiet` order (people already read win), `FRIENDS_FAILED`,
    the card's Try again, the app-wide `live`, re-read on reconnect.
12. §3.8 the rail: `JoinedChallenge`, `rankLine` over `gapWords`, the
    loading, offline, failed and waiting words, days boards, re-reads.
13. §4.2, §4.7 the check-in: `unloaded` and `unread`, every phase on the
    check-in surface, the new `missing` and `lost` texts, `lost` not live;
    §4.8 the question's `Question 3 of 6` description.
14. §5 the summary: the two not-loaded states, the new missing text, the
    hidden name in the title, the race row through `JoinedChallenge`, the
    undo strip's label.
15. §6, §7 `LoadRetry` on the list and setup cards; ordering leaves the mode
    at one row; the back button names its parent.
16. §8.1 the picker's reasons and their words and foot buttons; §8.2 "Same
    as" names the row it fills; the sum-goal rule is decided (I-37).
17. §9 first run: the pill in the top row; the always-present foot status;
    no "How your data works" disclosure (I-36); the profile words match
    Edit profile (I-35); finishing ends on the shared link it opened on.
18. §10 the landing rewritten as the P7.5 board (`LANDING_TILES`, the
    headline tile, the sample challenge, `from`); §10.2 the space card's
    new words, always drawn, the landing's alone.
19. §11.1 `NO_HANDLE`, the field's error and focus rules, `returnTo` with
    the query kept, `returnPathFor`'s rules and its serializer trap with
    vectors; §11.2 `Back` to `from`, Sign in always to `/sign-in` carrying
    `from`, the rows' labels.
20. §15 rewritten as a status table (fixed on the web, or kept apart); §16
    and the scope table name the new functions and hooks.
21. Cross-file pass (same day), from the other specs' editors, each checked
    against `origin/main` (`nav.js`, `permalinks.js`, `oneTap.js`,
    `Checkin.jsx`) and the other file: the conventions say every
    `[App name]` is `AppWords.name` (I-2; §2.3's brand named a constant
    that no spec has); §1.1 lists 12 §7.10's four `Shared/` files; §1.3
    drops a callback-path URL before the `?ref=` capture and says
    `onOpenURL` never completes a sign-in (C-41); §2.2 matches
    `/profile/edit` in any case and escaped, with two `tabForPath` vectors,
    and a malformed escape never crashes; §2.6 the path monitor's order
    (`sync` first, then the store); §2.10 the check-in and foot placements
    point at 10 §9.7; §2.15 names what 12 §9.4 builds on and 12's
    `.loadErrorCard(active:)`; §3.5 the one-tap yes or no keeps one name
    (`{name} done today`) with the toggle traits; §4.3 the card's
    `position` and §4.6 the context column's `About {name}`; §7.4
    `remindsHere(checkin, device, live)`; §9 the steps use `flowStep`;
    §11 `returnTo` is held by `AuthSession` until the router takes it (03
    §3.4); §11.1 a dropped callback URL leaves the screen idle with no
    words.
    Already here, unchanged: the sync words' `waited`, LoadErrorPrompt's
    rule, GoalWatcher's `retract`, ToastHost's `hold`, the boot chrome's
    early `onboardedAt`, the gate, `publicPageOf`, the refused overlays,
    I-35 and I-36, `dueSoon`, `FRIENDS_FAILED`, `rankLine` with `daysFmt`
    and the landing model. Not applied: 10's request to stop saying 44 pt
    for the ledger's row names (§3.7, §15 row 15), because 00 §8 I-30, which
    binds, keeps 44 pt rows on iOS.

Left for the spaces pass (unchanged on purpose): §2.11's
`SpaceStore.initSpaces` at boot; §3.8's group-challenge branch of
`JoinedChallenge` (reading a group's challenge across its members) and the
space board's reads; the space privacy notes in §3.5 and §3.8 (only the
constant's name and I-1 reference were updated); `groupPagePath`. (Done in
the spaces pass, 2026-11-01: see the next entry.)

Not changed ([C]): the web's page and step motion (P7.4) and the iOS
standalone viewport fix (native navigation already pushes, pops and
presents); the browser tab titles (`useDocumentTitle`), beyond the window
titles already given.

Verification pass (same day): every changed hunk re-read against
`origin/main`, and the `publicPageOf`, `flowOf`, `tabForPath` and
`returnPathFor` vectors run again with node (all match). Corrected:

- §2.6: signed out the web's `SyncStatus` returns nothing, its hidden
  status line included, so nothing is announced either; the text said the
  connection announcements still ran. `SyncStatus.online` stays live for a
  public page's own offline words.
- §4.8: the question's "Question 3 of 6" was an `.accessibilityHint`,
  against 10 §9.11 and its §10 string table, which read `position` as the
  heading's value; it now defers to 10 (a hint can be turned off).
- §2.10: `LoadRetry`'s `attempt` counts every retry that came back, as
  `useLoadRetry` does, not only the failed ones.
- §2.10: the check-in toast placement covers every state of the check-in's
  page (all on the dark surface since §4.2), as 10 §9.7 and the web's
  `Toast.module.css` say; the summary is a light page and keeps the foot.
- §10: the trend tile's `metaShort` (its meta without ` this month`, drawn
  on iPad) is named as `landingModel.js` names it.

### 2026-11-01: spaces and groups (pass 2, D-24, D-25)

From this branch's web code: `app/effects/useBoot.js` (the spaces store at
boot, its hold during an early sign-in), `app/SyncStatus.jsx` and 02's
`heldWords` (the held words, drawn at once, the pill marked held),
`app/RunningClock.jsx` (a closed group's category as words, Stop kept),
`app/Composer.jsx` and `utils/shareCompose.js` (`spaceRefusedToast`,
`payloadPlace`), `screens/home/{HomeToday,HomeChallenge}.jsx` and
`utils/homeModel.js` (`spaceSentence`, the closed row, `notedLedger`, the
rail's null readings and its group lead), `screens/log/LogSheet.jsx` (the
closed refusal and picker), `utils/trackerPageLog.js#privacyFor`,
`utils/journal.js#spacePhotosWords`, the store's check-in leak words. New
§15 row 18. Nothing compiled or run.

### 2026-11-01: final sweep (working tree over `a1a2ca3`)

Against the final code sweep's working tree over `a1a2ca3` (S1 to S8, uncommitted when read on 2026-11-01; its line numbers are cited as that tree has them). Home's privacy note reads `spaceSentence` over `{ name,
kind, open }` (`HomeToday.jsx:188`): an Open Social group is `a group`,
groups of both kinds `groups`, and the mix with your own space `… your
private space or a group` (S2). The wave 6e notes name `a1a2ca3`. Nothing
compiled or run beyond the node vectors 05 cites.
