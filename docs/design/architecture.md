# Concept D: front-end architecture

How the new UI is put together in code. `spec.md` says what it looks like and
how it behaves; this file says where things live and the rules every file
follows. `data-map.md` lists the store, service and util calls a screen makes.

## Layout

```
src/
  main.jsx              boot: the three global stylesheets, ?ref= capture, the
                        theme, the mobile autofocus guard (a text field that
                        mounts focused on a touch device is blurred unless a
                        tap brought it: utils/mobileAutofocus.js) and the update
                        check, then the data router; nothing visual
  app/                  the shell and app-wide behaviour
    routes.jsx          the one route table (createBrowserRouter)
    AppRoot.jsx         the root route: the app-wide effects, then the gate
    gate.js             the gate's phase, pure (html[data-app] = booting |
                        signed-out | onboarding | ready), and signedOutView:
                        what a signed-out address draws
    screens.jsx         every screen as a React.lazy chunk (S), the Suspense
                        wrapper (Lazy), preloadScreen, preloadScreens (all,
                        once idle after boot) and screenReady
    Shell.jsx           the four places: TabBar (phone) or Sidebar (desktop),
                        the outlet; signed out, PublicLayout instead
    PublicLayout.jsx    a public page's frame signed out (P6.19): the skip link,
                        the tab's title, the outlet and PublicBar, drawn twice
                        (CSS shows one); PublicLayout.module.css styles both
    PublicBar.jsx       the way in: Create an account and Sign in, the foot on
                        a phone, a banner with the brand on desktop
    FocusLayout.jsx     the layout for flows (check-in, create, first run), FocusScreen
    Screen.jsx          Screen (<main id="main" data-screen>), ScreenHeader, ScreenBody, Page
    RecordRoute.jsx     the record permalinks: a tracker, a challenge or an entry
    OverlayHost.jsx     draws app/overlays.js: the composer, the log sheet and
                        the report sheet, each in an error boundary
    Composer.jsx        the Bluesky composer, drawn by OverlayHost
    SyncStatus.jsx      the offline and syncing words; syncWords.js picks them, pure
    RunningClock.jsx    the strip for the one running clock
    BootScreen.jsx      the boot screen and a route's loading fallback: a
                        flow's or first run's shape, offline, else a place's
    BootPlaces.jsx      the places' loading shapes (Home, Trackers, the board,
                        Friends, You, a profile, a record's page, any other)
    RouteError.jsx  SkipLink.jsx
    pageTransition.js   transitionFor: which way a route change moves, pure
    viewTransitions.js  withPageTransitions (the router's navigate, Back and
                        Forward drawn as view transitions) and stepTransition
    effects/            the root's global effects, one file each: RouterBridge,
                        PageTransitions, PreferencesSync, Toaster, LevelWatcher, GoalWatcher,
                        ReconcileTimerWatcher, Celebration, SignInPrompt,
                        LoadErrorPrompt; and two hooks, useBoot (the init
                        calls) and useStateToast (a toast that stands for a state)
    nav.js              paths (trackerPath, profilePath, ...), the route helpers
                        (tabForPath, flowOf, recordTarget, publicPageOf), the
                        open* movers that replaced uiStore's, goBack / useBack
                        (isPushed), and usePublicBack for a public page
    overlays.js         app-wide sheet and dialog state: the composer (held
                        during a check-in), the log sheet, the report sheet
    keyboard.js         the shortcut layer (its on/off setting is state/checkinDevice.js)
    useRouteFocus.js    focus <main> after a route change; on a POP (Back, Esc
                        out of a flow) the control that opened the page left
                        takes it back, else <main>
    useFocusClear.js    scroll a focused control clear of what is drawn over
                        the page (the running clock strip, a toast that stays)
    theme.js            System/Light/Dark: resolve, apply, persist; PREPAINT_SCRIPT
  ui/                   presentational primitives; no imports from state/, services/ or app/
    fonts.css           the self-hosted fonts (@fontsource)
    tokens.css          every colour, size and font token, light and dark
    base.css            reset, type defaults, the home-screen app's viewport
                        (iOS 26), focus ring, data-surface, the page
                        transitions' motion, reduced motion, the .sr and
                        .sr-focusable utilities
    <Name>.jsx + <Name>.module.css
    icons.jsx  labels.js  useIsoLayoutEffect.js
    charts/             the chart primitives (MiniBars, Ring, MonthGrid, ...)
    shell/              TabBar, Sidebar, FocusBar, navIcons.jsx
    gallery/            the dev-only gallery behind ui-gallery.html
    index.js            barrel export
    README.md           the primitives' props, states and a11y notes
  screens/              one folder per place or flow, plus shared/
    home/ checkin/ checkins/ trackers/ tracker/ boards/ create/ log/
    friends/ groups/ challenge/ profile/ you/ settings/ notifications/
    achievements/ leaderboard/ moderation/ onboarding/ auth/ landing/ notfound/
    tracker/            also game/ journal/ project/ time/ (the parts of a page
                        that fit what it tracks) and settings/ (its rows);
                        OwnSpaceRecord (one of yours in a space this session
                        doesn't read)
    groups/             Groups and challenges, a group's page (GroupPage,
                        HeardFrom for a board read in part), New group, Start
                        something together
    shared/             pieces several areas draw: MissingRecord, LoadNotice,
                        TrackerGlyph, SpaceLinkConfirm (the ask before a group
                        is read, and StatePage, a page that is one state),
                        useEntryPrivacy (where an entry goes, in words)
  hooks/                kept hooks plus new view hooks (useHomeModel,
                        useCheckinFlow, useNextCheckin, useOwnRecords,
                        useLoadRetry, ...); useSignedOut (the one signed-out
                        flag) and useDocumentTitle (the browser tab's name:
                        useHeadingTitle, run by the three layouts, follows
                        the screen's h1; useDocumentTitle lets a screen name
                        itself)
  utils/                kept logic plus new pure models (checkin.js,
                        homeModel.js, trackerGlyph.js, trackerPage.js,
                        ownRecords.js, groups.js, spacesView.js (the words and
                        decisions for spaces and groups), spaceUri.js (the
                        space URI form), ...); a few kept modules touch the
                        device or the network (images.js, versionService.js,
                        didResolver.js, plcDirectoryService.js, haptics.js, ...)
  state/                the store (trackerStore.js) and its outbox, and small
                        stores: syncStore, toastStore, checkinDevice,
                        celebrationStore, loadErrorStore, notificationStore,
                        onboardingStore, shareStore, spaceStore (which spaces
                        and groups this account reaches, their members, each
                        group's closed code); router.js (the navigate bridge)
                        and uiStore.js (the composer hand-off)
  services/             the PDS, AppView and backend calls (data-map §3);
                        spaceService.js, the space and group host calls
  constants/            the kept vocabulary and presets (kinds.js, schemes.js,
                        ...); spaces.js (the space types and what each holds,
                        the policies, the refusal and closed codes, SPACE_COPY);
                        and app.js: the app's name, short name, tagline and
                        description (D-14)
  config/               pdsHosts.js, the hosts Create an account offers
```

Outside `src/`: `index.html` (the pre-paint theme script; its title,
`apple-mobile-web-app-title` and description are `%APP_NAME%` and
`%APP_DESCRIPTION%`, which `vite.config.js`'s `appWords` plugin fills in from
`constants/app.js`), `vite.config.js` (also the PWA manifest),
`ui-gallery.html` (the dev-only gallery), `public/` (`favicon.svg`, the PNG
icons that `scripts/icons/render-icons.mjs` renders from `scripts/icons/*.svg`,
and `sw-push.js`) and two Vercel functions, `api/og.js` (the share card) and
`api/share.js` (the `/s` page). Naming the app (D-14) is an edit to
`constants/app.js`.

The legacy UI (`src/components/**`, `src/styles/main/`, `public/theme.css`,
`chromeStore`, `useChrome`, `PageFrame`, `sheetRoutes`, `timelineStore`, the
timeline engine) was deleted at the swap (plan P2.11). Nothing in `app/`,
`ui/` or `screens/` brings any of it back, ever.

## Rules

1. **Primitives are presentational.** `src/ui/` never imports from `state/`,
   `services/` or `app/`, and never imports react-router (a router link comes
   in as `linkAs`). It takes props and calls callbacks. The dev-only gallery
   (`src/ui/gallery/`) may import `app/theme.js` for its theme switch.
   `check-tokens.mjs` enforces the folder imports.
2. **Screens own data access.** A screen reads the store with its hooks
   (`useTrackers()` and friends) and calls store actions and services. Pure
   derivations that are more than a few lines go in `src/utils/<name>.js`
   (testable with a check script) or a hook in `src/hooks/`.
3. **No hex in `src/` outside `tokens.css`.** Components use `var(--token)`.
   A tracker's colour comes from its label id via
   `utils/trackerGlyph.js#colorIdOf` (`utils/labels.js#labelOf`, else
   `'grey'`, so a tracker with no label never takes an ancestor's colour).
   Pass it to a primitive as `color`, which puts it on `data-label`
   (`ui/labels.js#labelAttr`); `tokens.css` maps `[data-label=…]` to the
   `--l-*` roles (`src/ui/README.md`, "Label colours"), so components write
   `background: var(--l-tint)`. A tracker's glyph is
   `screens/shared/TrackerGlyph.jsx` (`utils/trackerGlyph.js#glyphNameFor`).
   Outside `src/`, where no token can be read, a value is copied with its
   token named beside it: the manifest colour in `vite.config.js`,
   `api/og.js`, `api/share.js`, `public/favicon.svg` and the icon sources in
   `scripts/icons/` (the notification badge, `badge.svg`, is an alpha mask
   in plain white and black).
4. **CSS Modules.** Each primitive that draws has `Name.module.css` beside
   it (Dialog's styles live in `Sheet.module.css`); a screen folder may share
   one module (`screens/friends/Friends.module.css`). Global CSS is only
   `fonts.css`, `tokens.css` and `base.css`, which `main.jsx` imports once in
   that order; `base.css`'s `.sr` and `.sr-focusable` are the shared utility
   classes. No inline style objects except computed geometry: a size or a
   position, a custom property carrying a computed count or size (`--n`,
   `--cols`, `--tabs`, `--weeks`), and AvatarStack's stacking order.
5. **Both themes, always.** Never branch on the theme in JS. Every screen is
   shot in light and dark.
6. **Accessibility is part of done.** Spec §8. Native elements first; 44px
   targets; `:focus-visible`; one `h1` per screen; `aria-current`; dialogs
   trap focus and restore it; visual-only marks carry text; a control's name
   starts with the words it shows. The layouts name the browser tab from the
   screen's h1 (`hooks/useDocumentTitle.js#useHeadingTitle`); a screen calls
   `useDocumentTitle` only when its h1 doesn't say where you are (or as a
   public page signed out, spec §6). On a phone `--tabbar-h` is the height
   of the bar at the page's foot: the shell sets it for a sub-page's one-row
   foot (`data-tabbar="off"`), and a page with another bar (a flow's foot, a
   sticky Save, the public bar) sets its own and writes its own scroll
   padding when the shell's isn't enough; the shell's scroll padding and
   `app/useFocusClear.js` keep a focused control clear of the rest. A
   desktop toast keeps beside a column marked `data-column="main"`
   (`MainColumn` marks itself); under about 1240px, and on a page whose
   column isn't marked, it can reach over the column's end (spec §10.25).
   What changes out of sight is said in a polite status, filled just after
   it mounts when it arrives with a state (`screens/friends/ReadFailed.jsx`,
   `StatePage` in `screens/shared/SpaceLinkConfirm.jsx`). A control that a
   lock or the connection holds stays in reach, `aria-disabled` and
   described by why (spec §8). Check a screen with the harness's `--axe`,
   `--aria` and `--focus-walk` (Verification).
7. **Copy follows spec §7.** Plain, sentence case, no em dashes in UI copy, the
   three visibility words exactly, one privacy sentence per screen. Keep copy
   that changes what you do; cut copy that explains the design. A group is
   worded by where it is (`utils/groups.js#spacePlace` and `#placesWords`
   for a sentence; `utils/spacesView.js#spaceRowWord`, `#trackerVisibility`,
   `#remoteSpaceWhy` and `utils/homeModel.js#spaceSentence` take the group's
   kind), never as a space; the space and group leads and `notEncrypted`
   come from `constants/spaces.js#SPACE_COPY`, and `notEncrypted` is
   rendered as it is, never reworded.
8. **Offline stays offline.** Use the store's optimistic actions. Anything that
   needs the network (image upload, AppView reads, Bluesky posts, making or
   changing a group) says so in the UI when offline instead of failing
   silently. Every call the app waits on has a deadline, and a timeout is a
   failed read, said as one: through the backend 30 s by the proxy, 45 s for
   a space read or the group host, 120 s for an upload or clearing a space,
   8 s for the session check (`oauth-client-backend.js#fetchJson`,
   `PROXY_TIMEOUT_MS`, `SPACE_READ_TIMEOUT_MS`, `UPLOAD_TIMEOUT_MS`,
   `CLEAR_RECORDS_TIMEOUT_MS`, `SESSION_CHECK_TIMEOUT_MS`; a timeout is
   `code: 'TIMEOUT'`, so the drain keeps a write queued), and every AppView
   read 15 s, tried once (`services/supabase.js#APPVIEW_TIMEOUT_MS`). Only
   sign-out's revoke, which is best effort, has none.
9. **A failed load is never read as none, and a partial read never as
   everyone.** An own record or list the store doesn't hold is gone, empty
   or "not yours" only after a whole load this session
   (`utils/trackerPage.js#missingState`, `hooks/useOwnRecords`, data-map
   §1.2 and §1.3); until then the screen waits, or says it didn't load. A
   failed first load is said once: by a screen's own card
   (`hooks/useLoadRetry.js`, with Try again) or, where no screen draws one,
   by the app-wide toast (`app/effects/LoadErrorPrompt.jsx`,
   `state/loadErrorStore.js`). The lists of your own social records (the
   challenges you made and joined, follows, blocks) read
   `utils/ownRecords.js#ownRecordsState`, and the ones that hold records
   kept in spaces (your challenges and participations) also wait while a
   load folds in a set of spaces the last whole load didn't merge
   (`useOwnRecords({ spaces: true })`, the store's `spacesBehind`); a
   missing record says why with
   `screens/shared/MissingRecord.jsx`, which also says when the server
   refused a new tracker for good (the store's `refused`). States as built:
   spec §10.5.
   - **A read that came back in part** says what it found and that more may
     be missing; it never states a total, a rank or a count over everyone.
     A group board missing members lists those heard from with no place or
     total (`utils/spacesView.js#heardFromRows`, `screens/groups/HeardFrom.jsx`),
     and every other place a rank would show gives your own figure
     (`utils/groups.js#rankedBoard` hands back no rows for a partial board).
     A members read in part shows no member count
     (`spacesView#shownMemberCount`). A list of your groups says "none" only
     once `spaceStore`'s `ownListing` is `'ready'` (`spacesView#groupsListState`),
     and while that listing is out, rows shown and Your challenges each say
     one may be missing (`#groupsListShort`, `#challengesGroupsShort`); an
     empty Your challenges waits while the groups are first listed
     (`#challengesGroupsWait`).
     A connected tracker whose read the cap cut writes no day it couldn't
     see (`utils/connection.js#partialReadFloor`), nothing at all for a
     distinct count or a day from another field, and then shows no figure
     (`screens/tracker/settings/connectionNote.js#notedHero`, `#notedTile`,
     `utils/homeModel.js#notedLedger`).
   - **Held marks.** What the store keeps from a space it couldn't read
     whole, or can't write, carries `held: <code>` (a closed group's code,
     the sign-in's, or `'unreachable'`), and a failed space read never
     empties a space that is still in your list; only a space that leaves
     the list takes its records with it. Screens read the mark only through
     `utils/spacesView.js#heldKind`: `'closed'` (a group only) locks the
     record (`closedLockOf`: one line, its controls in reach and
     `aria-disabled`), `'stale'` shows it as this device last had it
     (`heldRowOf`, "May be out of date"). A link to your own record in a
     space this session doesn't read says it can't be opened here or didn't
     load (`spacesView#ownSpaceRecordState`), never gone.
   - **A day the store hasn't read** can't be built on: a write that reads
     the day's value (`stepCounter`, `tapToggle`, `editDay`, `clearDay`) on
     a day before the cut snapshot's `trimmedBefore`, or on an empty day of
     a space whose entries were listed only in part (`cutScopes`), is
     refused ("That day hasn’t loaded yet. Try again in a moment.") until a
     load reads it.
10. **The data layer never imports the app.** `state/`, `services/` and
    `utils/` never import `app/` or `screens/`, and `utils/` imports none of
    `state/`, `hooks/` or `ui/` either. Where the store needs the UI (the
    composer for a share preview), it calls `state/uiStore.js#openBskyCompose`,
    a registry in `state/` that the root fills (`app/OverlayHost.jsx`
    registers the handler with `setBskyComposeHandler`). Code outside a
    component navigates through `state/router.js`, which
    `app/effects/RouterBridge.jsx` fills.
    The space lane keeps its stores one-directional:
    `state/spaceStore.js` calls `services/spaceService.js` and never
    imports `trackerStore`, so the tracker store can import it and listen
    (`subscribeSpaces`). What the tracker store learns about a space goes
    back through spaceStore's own calls (`noteSpaceRead` for a closed code
    a read named, `confirmSpace` to ask the backend), and what spaceStore
    learns (a group closed, `cleared` after Delete what I wrote) reaches the
    tracker store through its subscription. `state/syncStore.js` imports
    neither: both write into it (`setSync`; the held changes by reason,
    `heldWhy`), and `app/SyncStatus.jsx` reads it.
11. **Spaces go through their owners.** A space URI is parsed and built
    only by `utils/spaceUri.js` (`parseSpaceUri`, `spaceOfUri`,
    `buildSpaceUri`, `buildSpaceRecordUri`, `groupKindOf`), never by hand.
    Every cross-reference between records passes
    `utils/spaceUri.js#sameRepo` (the store's `canReference`: the leak rule,
    `docs/SPACES.md`). The closed codes are one list,
    `constants/spaces.js#CLOSED_SPACE_CODES`: the codes
    `spaceStore#isSpaceClosed` refuses a put on and holds a queued op for,
    `services/spaceService.js` names from a failed read, the store marks
    records with, and `utils/spacesView.js#heldKind` and `#closedGroupWords`
    lock and word; no other module should keep a list of its own.
    `GONE_REFUSALS` (`not-member`, `deleted`, `deactivated`) is the
    narrower "gone for you" set (`hooks/useActivityItem.js`,
    `hooks/useGroupsChallenges.js`). One copy remains:
    `utils/groups.js#CLOSED_CODES` (read by `#isClosedCode`, which orders
    group rows and decides whether a group's page offers Delete what I
    wrote), because `constants/spaces.js` imports
    `services/trackerService.js` and the pure modules that read `groups.js`
    (`utils/challengeView.js`) stay off services (data-map §7);
    `scripts/check-groups.mjs` asserts the two match code for code. Writes
    into a space ride the outbox like any other; only a group's own changes
    (making one, adding and removing people, adding [App name], deleting
    it, Delete what I wrote) are spaceStore calls made now, which need a
    connection.

## Theme

- `tokens.css` declares light values on `:root` and dark values on
  `:root[data-theme="dark"]`.
- `app/theme.js` resolves System/Light/Dark (System follows
  `prefers-color-scheme` and listens for changes), sets `data-theme` and
  `color-scheme` on `<html>`, sets every `<meta name="theme-color">` to the
  live `--page` (`PAGE_COLORS` before the stylesheet has loaded: the same two
  colours, which check-tokens holds to `--page`), and caches the choice in
  local storage (`ui-theme`). The synced source of truth is
  `preferences.theme`, applied by `app/effects/PreferencesSync.jsx`. While
  the check-in's dark page is up, `FocusScreen` points the metas at
  `--checkin-page` (`setChromeColor`), so the browser chrome matches it.
- `index.html` ships two theme-color metas, one per `prefers-color-scheme`,
  and carries `theme.js`'s `PREPAINT_SCRIPT` verbatim (check-tokens fails if
  it drifts). The script reads the cached choice and sets `data-theme`,
  `color-scheme` and both metas before first paint, so there is no flash.
- The installed app's splash takes one colour for both themes: the manifest's
  `theme_color` and `background_color` are the check-in ink (`vite.config.js`),
  so a dark device doesn't flash white. Once the page loads, the metas and
  `theme.js` paint the bar per theme.

## Routing and navigation

- The data router (`createBrowserRouter`) lives in `main.jsx`; the table is
  `app/routes.jsx` (`SHELL_ROUTES` under Shell, `FOCUS_ROUTES` under
  FocusLayout). Routes in spec §6. Public permalinks keep their paths:
  `/profile`, `/profile/:actor[/:tab]`, `/profile/:actor/:nsid/:rkey[/…]` and
  its space form `/space/:authority/:type/:skey/:did/:nsid/:rkey[/…]`
  (`app/RecordRoute.jsx` sends a record to its screen through
  `nav.js#recordTarget`: a tracker, its history, its log sheet or its
  settings, a challenge, an entry, and a folder to Trackers),
  `/activity/:did/:rkey`, `/trackers/new`, `/settings` (Stripe's return),
  `/sign-in` and `/create-account` (signed in, both go to `/`), the `/s`
  share route (served by `api/share.js` before the app loads) and `?ref=`
  capture. There is no OAuth callback path: the backend returns to the
  address the sign-in gave it (by default the page it started from) with
  `session` and `did` added (`oauth-client-backend.js#signIn`). That address
  carries a one-time nonce (`?signin=`) the browser kept when the sign-in
  started, and `initialize()` takes the session only with it, so a link
  carrying `?session=&did=` alone signs nobody in. Legacy paths
  (`/feed`, `/challenges`, `/insights`, `/log`, …) redirect (`routes.jsx`
  `REDIRECTS`); any other unknown path is Not found.
- `app/nav.js` exports the paths and the `open*` movers, which navigate
  through the `navigate()` that `app/effects/RouterBridge.jsx` registers in
  `state/router.js`, so a store callback or a toast's action can move.
  `goBack` and `useBack` are the way out of a sub-page: back in history when
  the app pushed the page, else replace it with the parent, so a page opened
  cold from a shared link still leads into the app. The one legacy opener
  the store still calls, `openBskyCompose`, stays in `state/uiStore.js`
  (rule 10). The other legacy names (`openDetail`, `openHistory`,
  `openChallengeDetail`, `openUserProfile`, `closeSheet`) are kept as aliases
  in `nav.js`; nothing imports them now.
- Flows (a check-in and its summary, New tracker, New challenge and New
  group: `FOCUS_ROUTES`) use `FocusLayout`, and so does first run, which the
  gate draws. `nav.js#flowOf` names the flow routes, so for someone who may
  be signed in a flow's address boots in FocusLayout, never inside the tabs.
  Everything else signed in uses `Shell`. Signed out, the gate draws the
  landing at `/` and Create an account at `/create-account`, in neither
  layout (`app/gate.js#signedOutView`). A public page (P6.19, D-22:
  `nav.js#publicPageOf`, a profile and its tabs, a tracker's permalink and
  its `/history`, and a challenge and a check-in by either of their
  addresses) goes through the routes like any other, so its params,
  `RecordRoute` and the screen's error boundary work as signed in, and
  `Shell` draws it in
  `app/PublicLayout.jsx` instead of the app's chrome (no places, no account,
  no shortcuts). Any other address draws the sign-in there, which returns to
  it after OAuth. The screens read `hooks/useSignedOut.js` (the session
  resolved, nobody signed in) to drop what writes; never the store's status,
  which never leaves `idle` without an account.
- Back signed out is `nav.js#usePublicBack(parent)`: pushed, it pops; cold
  with a parent (a tracker's or a check-in's owner), the parent replaces the
  page; cold without one, a phone's "What is [App name]?" link to the
  landing and nothing on desktop. Every "did the app push this?" test goes
  through `nav.js#isPushed` (the key isn't `'default'` and the state isn't
  `FIRST_OF_VISIT`): a cold Back's replace carries that state, so the parent
  it puts in place is still the visit's first page, and so does a profile's
  tab press signed out (a replace too, so Back never steps through the
  tabs) on a page that wasn't pushed. The three flows (`NewTracker`,
  `NewGroup`, `NewChallenge`) ask it too, though no such replace lands on a
  flow.
- Every other replace that puts a page in place of the current one carries
  `nav.js#keepVisit(location, state)`, so on the visit's first page the new
  page is still the first and its Back goes to its parent, not out of the
  app: a tracker's `…/log` becoming its page; New tracker's step replaces
  and redirects, its Create and More's Duplicate; New group's and Start
  something together's way out when opened cold, and the group or
  challenge they land on; a group's delete; a challenge's delete, leave and
  its join flag; the check-in to its summary and back; first run's finish.
  Pushed, it returns `state` as it is; with nothing to merge it returns
  `FIRST_OF_VISIT` or `state` itself, never a new object, so a `<Navigate
  replace state={keepVisit(location)}>` doesn't see a new state on every
  render.
- The DOM contract the preview harness relies on: `<html data-app>` says
  which side of the gate is showing; every screen's root is one
  `<main id="main" data-screen="<route-key>" tabIndex={-1}>` holding exactly
  one `h1` (`app/Screen.jsx` and `FocusScreen` render it for most screens;
  first run and `RootError` render their own to the same contract);
  `[data-shell="app"]` marks Shell and FocusLayout, `[data-layout="focus"]`
  FocusLayout alone, `[data-shell="signin"]` the landing, the sign-in and
  Create an account, and `[data-shell="public"]` the public layout (never
  `signin`, which the harness reads as the sign-in page); a screen still
  loading is `data-screen="loading"`, the boot screen `data-screen="booting"`
  and an error page `data-screen="error"`. A public page keeps
  `data-app="signed-out"` and its screen's own key (`profile`, `tracker`,
  `challenge`, `activity`); its bar holds no `h1` and no `<main>`.
- Page transitions (spec §3.5 "Motion"): `main.jsx` makes the router through
  `app/viewTransitions.js#withPageTransitions`, which wraps
  `router.navigate` so a navigation to another screen asks React Router for
  a view transition (`viewTransition: true`) and writes its kind on
  `<html data-vt>` before the old page is captured; Back and Forward (a
  popstate heard before the router hears it) write theirs too. The kind is
  the pure `app/pageTransition.js#transitionFor` (forward, back, tab,
  present, dismiss, New tracker's steps, or none for the same screen),
  asserted in `check-shell`; `ui/base.css` draws each one, and the chrome
  that holds still (`tab-bar`, `sidebar`, `clock-strip`, `toasts`) names
  itself under `html[data-vt]` in its own CSS. `app/effects/PageTransitions.jsx`
  takes the attribute off when the router's transition ends (React Router's
  `UNSAFE_ViewTransitionContext`). A screen whose code isn't loaded yet
  would be captured as its loading frame, so a navigation to one changes at
  once; `screens.jsx#preloadScreens` loads them all once the browser is idle
  after boot, and a loaded screen's `lazy()` draws in the same render
  (`screenReady`). A flow whose steps live in state (first run, Start
  something together) moves them with `stepTransition(direction, update)`;
  the step's container carries `data-step`. Nothing runs under reduced
  motion or where the browser has no view transitions.
- Each screen is its own lazy chunk under a per-layout `errorElement`
  (`ScreenError`), so one broken screen shows an error inside the layout and
  the rest keeps working; `RootError` covers the root itself. A screen whose
  chunk vanished after a deploy reloads once (at most once per address in 30
  seconds); offline, its card says it opens once the device is back online,
  and it reloads then (`app/RouteError.jsx`).

## Overlays

Sheets (phone) and dialogs (desktop) are real overlays rendered in a portal
(`ui/Sheet`, `ui/Dialog`), not routes; a tracker's `…/log` permalink opens its
page with the log sheet. App-wide ones are held in `app/overlays.js` and drawn
by `app/OverlayHost.jsx`, which the root mounts above the gate: the log sheet
(`openLogSheet`, `screens/log/LogSheet.jsx`), the report sheet (`openReport`,
`screens/moderation/ReportSheet.jsx`) and the Bluesky composer
(`app/Composer.jsx`). The store asks for the composer through
`state/uiStore.js#openBskyCompose` (rule 10); one that arrives during a
check-in or over another overlay is held until nothing holds it
(`holdsCompose`). Each overlay sits in an error boundary, so one that fails to
load or draw closes with a toast instead of taking the page to its error. An
overlay holding a draft calls `setOverlayBusy`, which defers a pending app
update. Local sheets (adding people to a group, a screen's own confirm) are
local state in their screen; the double-stop resolver is not a sheet but a
card on the tracker's page (`screens/tracker/time/ReconcileCard.jsx`). A
sheet whose opener has gone when it closes gives focus to `<main>`
(`ui/Sheet`), and the screen may move it on to what took the opener's place.
A sheet that opens as another closes (that one's button opened it) takes the
closing one's scrim over before the first paint (`data-handoff` on the two
hosts), so the page behind keeps one dimness; `OverlayHost` unmounts a closed
overlay after the sheet's exit (`--dur-sink`).
Toasts go through the kept `state/toastStore.js`, drawn by the one
`app/effects/Toaster.jsx`, which holds a toast's timer while focus or the
pointer is inside it (`holdToast`; one with an action lives at least
`ACTION_TTL`, 8s), keeps it on desktop to the band right of the page's
column marked `data-column="main"` (`--toast-band`, at least 280px), and
hands focus to `<main>` when a toast goes with it inside (an open sheet
keeps it). A toast that stands for a state (the session over, a failed
first load) uses `app/effects/useStateToast.js`; while one is up the
Toaster publishes the room it takes (`--toast-room`), which the shell's and
FocusLayout's end and scroll padding and a page's own foot
(`--toast-foot-room`) take, and scrolls a control focused under it clear
(`app/useFocusClear.js`).

Signed out (a public page) the kinds that need an account (`compose` posts,
`log` logs, `report` is sent as you) never open: `OverlayHost` closes one at
once, before it draws, so a stray control can't put a sheet over a page that
writes nothing. Behind it the store refuses every mutation with no account
(data-map §5.7).

## Verification

- `npm run build` must pass.
- The check scripts for the area you touched pass (`node
  scripts/check-<name>.mjs`):
  - check-ins: `check-checkin`, `check-checkin-flow`, `check-checkin-setup`,
    `check-reminders`, `check-home`;
  - trackers: `check-trackers`, `check-tracker-form`, `check-tracker-models`,
    `check-timeprojgame`, `check-journalboard`, `check-connection`,
    `check-glyphs`;
  - people: `check-friends`, `check-groups` (groups, challenges, joining),
    `check-spaces` (the space declarations, the gates, both kinds of group,
    the space store and services against a fake agent and group host),
    `check-moderation`, `check-sharing`, `check-referrals`, `check-you`,
    `check-social-models`;
  - the shell: `check-shell` (nav, the gate, overlays, keyboard),
    `check-welcome` (the landing, first run);
  - the data layer: `check-store` (the store and outbox run whole against a
    fake PDS, an in-memory IndexedDB and two tabs);
  - the harness's fakes: `check-preview-social`.

  A lexicon or a space declaration also takes `npm run lint:lexicons`; the
  backend `cd backend && npm install && npm run check`; the consumer `cd
  jetstream-consumer && npm test`.
- `node scripts/design/check-tokens.mjs`: contrast of every declared token
  pair in both themes, no hex in `src/` outside `tokens.css`, rule 1's
  imports, no import of the deleted legacy UI from `app/`, `screens/` or
  `main.jsx`, every `var()` defined, and `index.html`'s pre-paint script and
  theme-color metas.
- `node scripts/design/check-controls.mjs` and
  `scripts/design/shoot-gallery.mjs` for the primitives (`src/ui/README.md`,
  Checks).
- The preview harness (`scripts/preview/shoot.mjs`, flags in
  `scripts/preview/README.md`) shoots each screen at phone and desktop sizes
  in light and dark; compare with `docs/design/artboards/png/`. A space or
  group screen is shot with `--spaces [words]` (the alpha, both kinds of
  group, a fake Open Social host; words such as `partial`, `refused`,
  `cut`) and `--groups` (the group host misbehaving). For a screen's
  accessibility add `--axe` (axe-core's WCAG A and AA rules, a
  violation fails the run), `--aria` (the accessibility tree) and
  `--focus-walk` (a Tab walk: a stop with no ring, covered or off-screen, or
  a keyboard trap fails it), then `scripts/preview/a11y-report.mjs <dir>`
  gathers the files into one report. axe-core is optional, outside
  `package.json`: `npm i --no-save --no-package-lock axe-core`.
