# Concept D: front-end architecture

How the new UI is put together in code. `spec.md` says what it looks like and
how it behaves; this file says where things live and the rules every file
follows. `data-map.md` lists the store, service and util calls a screen makes.

## Layout

```
src/
  main.jsx              boot: the global stylesheets, ?ref= capture, the
                        theme, the mobile autofocus guard (a text field that
                        mounts focused on a touch device is blurred unless a
                        tap brought it into the page; a sheet never opens on
                        one there: utils/mobileAutofocus.js) and the update
                        check, then the data router; nothing visual
  app/                  the shell and app-wide behaviour
    routes.jsx          the one route table (createBrowserRouter)
    AppRoot.jsx         the root route: the app-wide effects, then the gate
    gate.js             the gate's phase, pure (html[data-app] = booting |
                        deleted | signed-out | deleting | terms |
                        onboarding | ready), and signedOutView: what a
                        signed-out address draws
    screens.jsx         every screen as a React.lazy chunk (S), the Suspense
                        wrapper (Lazy), preloadScreen, preloadScreens (the
                        ones gate.js#screensAhead names, a few at a time,
                        once the first screen's code is here) and screenReady
    Shell.jsx           the four places: TabBar (phone), the plus in its middle
                        (D-76), or Sidebar (desktop),
                        the outlet; signed out, PublicLayout instead
    PublicLayout.jsx    a public page's frame signed out (P6.19): the skip link,
                        the tab's title, the outlet and PublicBar, drawn twice
                        (CSS shows one); PublicLayout.module.css styles both
    PublicBar.jsx       the way in: Create an account and Sign in, the foot on
                        a phone, a banner with the brand on desktop
    FocusLayout.jsx     the layout for flows (check-in, create, first run), FocusScreen
    Screen.jsx          Screen (<main id="main" data-screen>), ScreenHeader, ScreenBody, Page
    RecordRoute.jsx     the record permalinks: a tracker, a challenge, an entry
                        or an area (a folder)
    OverlayHost.jsx     draws app/overlays.js: the composer, the log sheet,
                        the report sheet, the import sheet, Accounts, who can
                        see a copy (D-35), Leave the app?, Search and
                        commands, Keyboard shortcuts, New area and New board
                        (D-49), each in an error boundary
    Composer.jsx        the Bluesky composer, drawn by OverlayHost
    bluesky.js          openOnBluesky: a profile, a post or a draft in the
                        Bluesky app picked, else the list of them (D-72)
    SyncStatus.jsx      the offline and syncing words; syncWords.js picks them, pure
    RunningClock.jsx    the strip for the one running clock
    BootScreen.jsx      the boot screen and a route's loading fallback: a
                        flow's or first run's shape, offline, the splash where
                        nobody is known ('neutral'), else a place's
    splash.js           the splash's switch, no React: holdSplash,
                        setSplashWords, endPrepaint, splashShowing, over the
                        one node ui/splash.js draws; SPLASH_PREPAINT_SCRIPT
                        (index.html's copy) and splashMarkup (vite.config.js)
    earlyReads.js       EARLY_READS_SCRIPT (index.html's copy): a public page's
                        first reads, begun for a visitor before the app's code
                        is here; utils/earlyFetch.js hands them to the page
    BootPlaces.jsx      the places' loading shapes (Home, Trackers, the board,
                        Friends, You, a profile, a record's page, any other)
    RouteError.jsx  SkipLink.jsx
    pageTransition.js   transitionFor: which way a route change moves, pure
    viewTransitions.js  withPageTransitions (the router's navigate, Back and
                        Forward drawn as view transitions), stepTransition and
                        revealTransition (the boot screen into the app)
    useBootReveal.js    the gate's phase as drawn: the boot screen the update
                        gate held gives way to the app, the words first; a
                        splash that is showing dissolves into it the same way
    effects/            the root's global effects, one file each: RouterBridge,
                        PageTransitions, PreferencesSync, Toaster, LevelWatcher, GoalWatcher,
                        ReconcileTimerWatcher, Celebration, SignInPrompt,
                        LoadErrorPrompt; and two hooks, useBoot (the init
                        calls) and useStateToast (a toast that stands for a state)
    nav.js              paths (trackerPath, profilePath, ...; PLACE_PATHS,
                        the places the keys and the palette go to, D-49), the
                        route helpers
                        (tabForPath, flowOf, recordTarget, publicPageOf;
                        placeOf, the place a page is shown in), the
                        open* movers that replaced uiStore's, goPlace and
                        goBindings (G then a letter), goBack / useBack
                        (isPushed), and usePublicBack for a public page
    overlays.js         app-wide sheet and dialog state: the composer (held
                        during a check-in), the log sheet, the report sheet,
                        the import sheet (openImportSheet, P8.6), Accounts
                        (openAccounts, P9.1), who can see a health tracker's
                        copy (askWhoCanSee, a promise of the answer, D-35),
                        Search and commands and its Keyboard shortcuts
                        (openPalette, openShortcuts), New area and New board
                        from anywhere (openNewArea, openNewBoard; D-49), the
                        sheet behind the plus (openAddSheet, D-76)
    keyboard.js         the shortcut layer: single keys (their on/off setting
                        is state/checkinDevice.js), a chord ('Mod+k') and a
                        sequence (a binding that is a map of next keys)
    commands.js         what a palette row or a tracker page's key does:
                        runCommand, pageOf, trackerBindings. Imported only by
                        lazy chunks (the palette, a tracker's page), never
                        by the shell (rule 20)
    useRouteFocus.js    focus <main> after a route change; on a POP (Back, Esc
                        out of a flow) the control that opened the page left
                        takes it back, else <main>
    useFocusClear.js    scroll a focused control clear of what is drawn over
                        the page (the running clock strip, a toast that stays)
    usePageFoot.js      a page's own bottom bar, measured for the shell; useNoTabBar, a page with no bar
                        (--foot-h): the running clock's strip sits on it on a
                        phone, in the room the foot grows by (--clock-h)
    theme.js            System/Light/Dark: resolve, apply, persist; PREPAINT_SCRIPT
    visits.js           counting visits (D-52): Vercel Web Analytics, asked for
                        once the page has loaded, only at the app's own address,
                        every event through utils/visits.js. The one file that
                        imports @vercel/analytics
  ui/                   presentational primitives; no imports from state/, services/ or app/
    fonts.css           the self-hosted fonts (@fontsource)
    tokens.css          every colour, size and font token, light and dark
    base.css            reset, type defaults, the home-screen app's viewport
                        (iOS 26), focus ring, data-surface, the page
                        transitions' motion, reduced motion, a scrolling
                        box's faded edges ([data-scroll-edges]), the .sr
                        and .sr-focusable utilities
    splash.js           the splash's markup, a string (needed before React
                        is): the mark from brandMark.js with its motion's hooks
    splash.css          the splash's look and motion, global because its node
                        is index.html's, outside the root (html[data-splash])
    <Name>.jsx + <Name>.module.css
    icons.jsx  labels.js  useIsoLayoutEffect.js  useJustDone.js
    usePicture.js       the first of some picture addresses that draws
    scrollEdges.js      what is hidden at an edge, measured (ScrollFoot's
                        fade and arrow, TabBar's fade, a box's mask)
    useKeyboardFill.js  a bottom sheet's fill under the iOS keyboard: page
                        content kept where the sheet's fixed layer ends, since
                        iOS clips fixed layers there (utils/keyboardFill.js)
    charts/             the chart primitives (MiniBars, Ring, MonthGrid, ...;
                        RouteLine, a workout's route as a line with no map,
                        P8.6; the charts with an axis, D-51: SeriesChart,
                        LinesChart, MonthHeat, WeekdayBars, SparkPair,
                        WeekGrid)
    shell/              TabBar, Sidebar, FocusBar, navIcons.jsx
    gallery/            the dev-only gallery behind ui-gallery.html
    index.js            barrel export
    README.md           the primitives' props, states and a11y notes
  screens/              one folder per place or flow, plus shared/
    home/ checkin/ checkins/ trackers/ tracker/ area/ boards/ create/ log/
    friends/ groups/ challenge/ profile/ you/ settings/ notifications/
    achievements/ leaderboard/ moderation/ onboarding/ auth/ accounts/ landing/ notfound/
    library/ palette/ feedback/ news/ invite/ community/ add/
    invite/             Invite friends (P52, D-78; rule 30): InviteSheet.jsx (an
                        app overlay), InviteCard.jsx (Friends and You),
                        InviteSlots.jsx (a place for each friend) and
                        InvitedBy.jsx (who asked, to a visitor), over
                        hooks/useInvites.js, useInviteTargets.js and
                        useInviter.js and the pure utils/invites.js,
                        inviteTargets.js and inviteLink.js
    community/          Community challenges (P55, D-81): Community.jsx (the
                        page), CommunitySection.jsx (on Groups and challenges)
                        and CommunityCard.jsx, over hooks/useCommunity.js,
                        state/communityStore.js, services/communityService.js
                        and the pure utils/community.js and communityView.js.
                        What makes a challenge one is the account it is in:
                        ask utils/community.js#isCommunity, never the record
    news/               Updates, the news about the app (P42, D-68; rule 27):
                        News.jsx (the page, and setting it up), NewsItem.jsx
                        (one), NewsEditor.jsx (writing and editing one),
                        Markdown.jsx (its text, from utils/markdown.js's
                        blocks) and parts.jsx (the byline, the picture, the
                        Allow sheet and its gate), over hooks/useNews.js,
                        state/newsStore.js and newsWriter.js,
                        services/newsService.js and the pure utils/news.js
                        and newsEdit.js
    add/                the sheet behind the tab bar's plus (P50, D-76):
                        AddSheet.jsx, an app overlay, over the pure
                        utils/addSheet.js; a log made by the press itself,
                        its toast and its Undo are hooks/logNow.js, which a
                        count's own plus goes through too (P7.23)
    feedback/           the feedback board (P35, D-61; rule 25): Feedback.jsx
                        (the board), FeedbackItem.jsx (one piece of feedback
                        and its replies), FeedbackSheet.jsx (Send feedback, an
                        app overlay), ModeratorSheets.jsx (Set status, the
                        owner's Moderators) and parts.jsx (the vote button,
                        the Allow sheet and its gate), over hooks/useFeedback.js,
                        state/feedbackStore.js, services/feedbackService.js
                        and the pure utils/feedback.js
    palette/            Search and commands (P24, D-49): Palette.jsx (the
                        field and its list, over hooks/usePalette.js) and
                        ShortcutsSheet.jsx (every key), both app overlays
    accounts/           the accounts on this device (P9.1): AccountsSheet.jsx,
                        AccountFace.jsx (an account's face and its row) and
                        useIdentityLookup.js, which auth/SignIn.jsx shares
    library/            Books, Films and Coffee (P10, D-31): LibraryParts.jsx (the
                        shelf, or the diary and watchlist, on the page),
                        LibrarySheet.jsx (the sheet, which hands a book to
                        BookSheet.jsx and a film to FilmSheet.jsx; the
                        search, the access line), LibrarySection.jsx (the
                        settings section), LibraryDraftFields.jsx (New
                        tracker's fields), Cover.jsx, LibraryList.jsx (a
                        list's first rows and the rest, and the states of a
                        read) and LibraryAccess.jsx (the access line and its
                        button). Coffee (P56, D-82): CoffeeParts.jsx (the
                        brews, beans and gear on the page), BrewSheet.jsx,
                        BeanSheet.jsx and GearSheet.jsx, over
                        CoffeeFields.jsx (what the three share)
    area/               an area's page (P8.4, D-27; a folder's permalink):
                        Area.jsx and AreaSheets.jsx (Add, Edit details,
                        Delete), over hooks/useArea.js
    tracker/            also game/ journal/ project/ time/ (the parts of a page
                        that fit what it tracks; workout/ is a workout's
                        Import from a file, ImportSheet.jsx, P8.6),
                        MetricTiles.jsx (its metrics
                        as tiles, or rows in the inspector, P8.2),
                        Trends.jsx (its trends, yours or someone else's,
                        and By day of the week) with KeepOnBoard.jsx (the
                        trend kept as a board's chart; D-51) and
                        settings/ (its rows; MetricsSection.jsx and
                        MetricsEditor.jsx, the Metrics section)
    trackers/           the place's three views under one header
                        (TrackersTop.jsx, ViewSwitch.jsx): Trackers.jsx (the
                        list), Board.jsx, Insights.jsx (D-51);
                        TileSheet.jsx (how one tile is displayed, D-58,
                        and its place); moveTile.js (a tile to another
                        place in its group, D-80)
    challenge/          also HowItsGoing.jsx: a challenge's lines against
                        the pace, and a group's week together (D-51)
    shared/             pieces several areas draw: MissingRecord, LoadNotice,
                        TrackerGlyph, RouteFigure (a stored route decoded and
                        projected for RouteLine, in the tracker's colour),
                        TilePicture (a board tile's one picture, wherever a
                        tile is drawn from a model, D-58),
                        OrderList (a list while its order is changed),
                        SharedTotal (what everyone in a challenge has added
                        up toward one target, on a card, D-81),
                        rowAction (a tracker's row button, built once for
                        Home and Trackers over utils/oneTap.js), LimitNote
                        (a free limit's sentence with Support the app),
                        WhoCanSeeSheet (asked before a health tracker is
                        copied, D-35)
  hooks/                kept hooks plus new view hooks (useHomeModel,
                        useCheckinFlow, useNextCheckin, useOwnRecords,
                        useLoadRetry, ...); useSignedOut (the one signed-out
                        flag) and useDocumentTitle (the browser tab's name:
                        useHeadingTitle, run by the three layouts, follows
                        the screen's h1; useDocumentTitle lets a screen name
                        itself); useRemoteEntries (someone else's entries
                        for one tracker, for its metrics, P8.2);
                        usePrivateInputLocks (a form row's private inputs
                        locked with their reason, P8.3); useArea (an area's
                        page: the join and its edits, P8.4); useLibrarySheet
                        and useCatalogSearch (Books and Films' sheet: its
                        access, its saves, the search, P10); useSteps (a
                        long list drawn as it comes into reach);
                        useChartModels (a custom board's charts, each
                        worked out once);
                        useAppSuggestions (the trackers the account's other
                        apps suggest, read once and kept in memory, D-45);
                        useChallengeLines (whose days a challenge's lines
                        draw and where each was read from, D-51)
  utils/                kept logic plus new pure models (checkin.js,
                        homeModel.js, trackerGlyph.js, trackerPage.js,
                        ownRecords.js, ...); units.js, figures.js,
                        trackerMetrics.js and fieldPrivacy.js (a form
                        column's visibility, the row's private part and
                        what each audience reads, P8.3) are frozen cores
                        (rules 11 and 12), and so is areas.js (an area's
                        join, its private part and its words, P8.4, rule
                        13), and workout.js (a form's workout mode: the
                        sports, the known columns, moving time, a row's
                        figure and the default metrics, P8.5, rule 14),
                        and route.js (a workout's route: the trim, the
                        stored line, its projection and the import's keys,
                        P8.6, rule 15) with routeParse.js (the GPX and FIT
                        readers and a workout's summary, split out so only
                        the import loads them); library.js (Books and
                        Films: every record they write in Bookhive and
                        Popfeed, the shelf, the diary and their words,
                        P10, rule 16); coffee.js (Arabica's records as the
                        page reads them) and coffeeEdit.js (the sheets'
                        drafts and every record they write, split out so
                        only a sheet loads it; P56, rule 16); palette.js (what Search and commands
                        lists, how a search ranks it and its words) and
                        shortcuts.js (every key and its words: what the
                        bindings, the palette's hints and the Keyboard
                        shortcuts sheet all read; P24, rule 20);
                        visits.js (what a counted visit says of an address:
                        the route it matched, never the address; D-52);
                        trend.js (one tracker over time),
                        insights.js (everything at once) and
                        challengeLines.js (a challenge's people), the
                        models every chart with an axis draws (D-51, rule
                        22);
                        challengeStreaks.js (a challenge won on days: runs
                        and the weeks or months that count, which sql/039
                        has too) and challengeAgain.js (Do it again; D-67);
                        challengeMake.js (the kinds New challenge sets up
                        with New tracker's own editors, apart from groups.js,
                        which Home loads; D-57);
                        metricForm.js is the Metrics
                        editor's model over trackerMetrics.js (and, like
                        trackerForm.js, reads fieldPrivacy.js), and
                        rowLocks.js applies a row's locked inputs (the
                        required check and the write skip them) over
                        fieldPrivacy.js; a few kept modules touch the
                        device or the network (images.js, keptPictures.js,
                        versionService.js, updateGate.js, didResolver.js,
                        plcDirectoryService.js, haptics.js, ...)
  state/                the store (trackerStore.js), its outbox and its
                        snapshot on the device (deviceCopy.js), and small
                        stores: syncStore, toastStore, checkinDevice,
                        celebrationStore, loadErrorStore, notificationStore,
                        onboardingStore, shareStore, spaceStore,
                        libraryStore (Books and Films' records as read,
                        P10), countedSources (what a connected tracker's
                        source held when it was last counted),
                        deletionStore (an account whose data is being
                        deleted, rule 17), limitsStore (the free limits
                        as last answered, rule 19), deletedHere (the public
                        records this page deleted this session, in memory,
                        so the index's copy of one doesn't stand on in a
                        feed, spec §10.59); router.js (the
                        navigate bridge) and uiStore.js (the composer hand-off)
  services/             the PDS, AppView and backend calls (data-map §3);
                        ownRepo.js (your own public records read straight
                        from your host, the backend asked for what it
                        doesn't answer plainly); theirEntries.js (someone
                        else's entries, whole, kept for their next tracker);
                        routeFiles.js (Import from a file's reader, P8.6)
                        and routeParse.worker.js, the app's one Web Worker,
                        here and not in utils/ since they touch File and
                        Worker: the worker wraps the pure utils/routeParse.js;
                        catalogService.js (Bookhive's search, Wikidata's
                        films) and libraryService.js (another app's
                        records read whole and written in order, P10);
                        accountDeletionRunner.js (Delete account's run) and
                        accountDeletionService.js (an account taken off this
                        device, D-32; in the first file, never on demand)
  constants/            the kept vocabulary and presets (kinds.js, schemes.js,
                        spaces.js, ...) and app.js: the app's name, short
                        name, tagline and description (D-14)
  config/               pdsHosts.js, the hosts Create an account offers
```

Outside `src/`: `index.html` (the update check's script,
`utils/updateGate.js#UPDATE_CHECK_SCRIPT`; the pre-paint theme script; the early
reads script and, under it, the slot `vite.config.js`'s `screenAhead` plugin fills
with the files of the screen a visitor arrives at; the splash's pre-paint
script and its slot, `<!--BOOT_SPLASH-->`, which `vite.config.js`'s
`bootSplash` plugin fills from `ui/splash.js`; its title,
`apple-mobile-web-app-title` and description are `%APP_NAME%` and
`%APP_DESCRIPTION%`, which `vite.config.js`'s `appWords` plugin fills in from
`constants/app.js`, and its tab icons' addresses carry `%APP_ICON%`, a hash of
`favicon.svg`, so a new drawing is a new address), `vite.config.js` (also the PWA manifest),
`ui-gallery.html` (the dev-only gallery), `public/` (`favicon.svg`, `favicon.ico` and the PNG
icons, all written by `scripts/icons/render-icons.mjs` from the mark's one
drawing, `src/ui/brandMark.js`, and `sw-push.js`, `sw-install.js` and
`sw-pictures.js`, the app's parts of the service worker, which
`vite.config.js`'s `oneWorker` plugin puts into `sw.js`), `brand/` (the brand
kit for use outside the app: icons, profile pictures and banners, written by
`scripts/brand/render-brand.mjs`; `brand/README.md`) and three Vercel
functions, `api/og.js` (a link preview's card), `api/page.js` (the shell with
a page's tags, for link readers) and `api/share.js` (the `/s` page, for links made before 2027-01-01), with
what the first two are made of in `og/` (`docs/OG.md`, D-44).
The app's name (D-14) is in `constants/app.js`; its mark (D-42) is
`ui/BrandMark.jsx` over `ui/brandMark.js`.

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
   A tracker's colour comes from its colour id via
   `utils/trackerGlyph.js#colorIdOf` (`utils/labels.js#labelOf`, else
   `'grey'`, so a tracker with no label never takes an ancestor's colour):
   a label id, or a hex of the owner's own (D-37), the one hex a screen
   ever handles, and only as data. Pass it to a primitive as `color`, which
   puts it on `data-label` (`ui/labels.js#labelAttr`); `tokens.css` maps
   `[data-label=…]` to the `--l-*` roles for a label, and
   `utils/labelStyles.js` writes the same roles for a hex, worked out by
   `utils/customColor.js` (`src/ui/README.md`, "Label colours"), so
   components write `background: var(--l-tint)` and never know which it is.
   Never set a `--l-*` role inline and never read a hex's roles in a
   component. A tracker's mark is its emoji, drawn by
   `screens/shared/TrackerGlyph.jsx` (`utils/trackerGlyph.js#emojiFor`).
   What a new one wears before its owner picks is `utils/trackerMark.js`'s to
   say, from its name (D-77), and nobody else's.
   Outside `src/`, where no token can be read, a value is copied with its
   token named beside it: the manifest colour in `vite.config.js`,
   `og/board.js` (which `check-link-previews` holds to `tokens.css`) and
   `api/share.js`. The scripts that draw the mark and the
   banners read `tokens.css` itself (`scripts/icons/lib.mjs#readTokens`,
   `markPaints`), so the icons, the favicon and `brand/` type no colour of
   their own: the notification badge is an alpha mask, in greys that are
   strengths, and the banners add only white and black at a strength (a
   card's glass, a shadow).
4. **CSS Modules.** Each primitive that draws has `Name.module.css` beside
   it (Dialog's styles live in `Sheet.module.css`); a screen folder may share
   one module (`screens/friends/Friends.module.css`). Global CSS is only
   `fonts.css`, `tokens.css`, `base.css` and `splash.css` (the splash's node
   is `index.html`'s, outside the root, so no module can reach it), which
   `main.jsx` imports once in that order; `base.css`'s `.sr` and
   `.sr-focusable` are the shared utility classes. No inline style objects except computed geometry: a size or a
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
   foot (`data-tabbar="off"`) and for a page further in with no bar
   (`data-tabbar="none"`, `usePageFoot.js#useNoTabBar`: the home indicator's
   inset alone), and a page with another bar (a flow's foot, a
   sticky Save, the public bar) sets its own and writes its own scroll
   padding when the shell's isn't enough; the shell's scroll padding and
   `app/useFocusClear.js` keep a focused control clear of the rest. A
   desktop toast keeps beside a column marked `data-column="main"`
   (`MainColumn` marks itself); under about 1240px, and on a page whose
   column isn't marked, it can reach over the column's end (spec §10.25). What changes out of sight is
   said in a polite status. Check a screen with the harness's `--axe`,
   `--aria` and `--focus-walk` (Verification).
7. **Copy follows spec §7.** Plain, sentence case, no em dashes in UI copy, the
   three visibility words exactly, one privacy sentence per screen. Keep copy
   that changes what you do; cut copy that explains the design.
8. **Offline stays offline.** Use the store's optimistic actions. Anything that
   needs the network (image upload, AppView reads, Bluesky posts) says so in
   the UI when offline instead of failing silently.
9. **A failed load is never read as none.** An own record or list the store
   doesn't hold is gone, empty or "not yours" only after a whole load this
   session (`utils/trackerPage.js#missingState`, `hooks/useOwnRecords`,
   data-map §1.2 and §1.3); until then the screen waits, or says it didn't
   load. A failed first load is said once: by a screen's own card
   (`hooks/useLoadRetry.js`, with Try again) or, where no screen draws one, by
   the app-wide toast (`app/effects/LoadErrorPrompt.jsx`,
   `state/loadErrorStore.js`). The lists of your own social records (the
   challenges you made and joined, follows, blocks) read
   `utils/ownRecords.js#ownRecordsState`; a missing record says why with
   `screens/shared/MissingRecord.jsx`, which also says when the server
   refused a new tracker for good (the store's `refused`). States as built:
   spec §10.5.
10. **The data layer never imports the app.** `state/`, `services/` and
    `utils/` never import `app/` or `screens/`, and `utils/` imports none of
    `state/`, `hooks/` or `ui/` either. Where the store needs the UI (the
    composer for a share preview), it calls `state/uiStore.js#openBskyCompose`,
    a registry in `state/` that the root fills (`app/OverlayHost.jsx`
    registers the handler with `setBskyComposeHandler`). Code outside a
    component navigates through `state/router.js`, which
    `app/effects/RouterBridge.jsx` fills.
11. **Measured figures and metrics go through the adapter.** A tracker or column with a
    `dimension` stores base units (D-24). Compute on the stored numbers as
    they are; print and take typed figures only through `utils/figures.js`
    and `utils/figureHelpers.js`, and keep the free-text path byte-identical
    (`measuredFigure(...) ?? <the old code>`). Never write a display number
    into a record. A tracker's metrics (D-26, P8.2) are worked out only by
    `utils/trackerMetrics.js`, on the same record numbers, and printed and
    typed through it. `units.js`, `figures.js` and `trackerMetrics.js` are
    frozen: screens and models build on their exports, and a change to one
    is a pass of its own with its check script (`check-units`,
    `check-metrics`).
12. **Every broadcast surface reads `publicValueOf` and `broadcastFields`.**
    The owner's form rows are joined with their private parts (D-26, P8.3),
    so `row.value` can hold private values. The Friends feeds and their
    cards, Activity, public profiles and their tiles, Bluesky posts and OG
    cards start from a row's public value (`utils/fieldPrivacy.js`
    `publicValueOf`, `broadcastValue`, `broadcastRows`) and print only the
    columns whose own visibility is public (`broadcastFields`,
    `fieldOnBroadcast`; `metricOnBroadcast` and `goalOnBroadcast` for a
    figure worked out from them); someone else's view of a tracker reads
    `viewerRows` and `metricShownToOthers`. Every write that re-puts a row
    starts from `publicValueOf` or `unjoinRow`, never `row.value`, and no
    public record ever names a part. A private value is never lost to a
    refusal of its public write, but for a second tab on the same outbox
    whose pass took an op this page queued (whenever that pass ran), the
    part's own write refused for good (dropped and said by the
    dropped-write toast, as any refused put) and an outbox the browser
    evicts (`docs/SPACES.md`); a stale part, a part
    merged column by column (a value from a write that may not have
    landed beside the host's entry) or an orphan can remain, and a part
    op's `versions` have no hard cap (one more per round whose answer
    never came, and per relaunch or sign-in with an edit while it is
    queued), the accepted costs. A row's entry and its part (an area's
    folder and its part) are queued in one outbox transaction
    (`enqueueBatch`), the part op carrying `versions` tagged with the entry
    op's `since`; the drain sends a part only after the public write it
    follows; a refusal of that write takes only the versions that rode
    with refused writes (never those of a write that may have landed: an
    op this page didn't queue, or whose request got no answer) and sends
    the newest one tagged 0 (the host's part, or one written alone) or
    riding with a write that landed, merged with any later one whose
    write's answer never came (`trackerStore#drainOrder`, `partDecision`,
    `mayHaveLanded`; nothing is decided while a newer write is queued, and
    always before the refused op leaves the outbox), and clears `partsAt`
    (`folderPartsAt`), so no part is written blind until a whole read
    (`holdSentPart`, `_partsDecidedAway`); a row's delete and an
    import take only a part the store holds (never blind), and a part
    whose entry is gone is kept, read by nothing (there is no sweep).
    `fieldPrivacy.js` is frozen with the rule 11 cores
    (`check-private-fields`).
13. **An area's members are written through the store's split.** The UI
    says Area; the record is a folder (D-27, P8.4). A public folder never
    names a space tracker, so an area's whole ordered member list goes
    through `trackerStore#setAreaMembers` (or `createFolder`, `createArea`,
    `seedArea`, `updateFolder` and `toggleFolderMember`, which share its
    split): the folder takes the public members, the private part in the
    personal space the whole order. An edit starts from
    `areaMembersOf(folder).order`, never `folder.value.members`, so the
    members a screen doesn't draw keep their slots (the one exception is a
    plain area, with no part held and no space URI in its members: the
    store's own toggles and delete cascades keep its raw members and write
    it exactly as a folder always was, so `updateFolder` and
    `toggleFolderMember` reach the split only when a space member or a part
    is involved); no edit writes a part
    this session hasn't read (`areaGateFor`; deleting an area deletes its
    part where the gate is `'ready'`, and a second whole load's sweep deletes a
    part whose folder is gone: not one whose folder's delete is still
    queued, nor one of an area deleted this session), the drain sends a part only after its
    folder's write (and drops it with a refused one), and the folder never
    names its part. A
    screen reads which folders are areas, the join and the words from
    `utils/areas.js`, frozen with the rule 11 cores (`check-areas`); a
    group's descriptor folder is never an area.
14. **A workout is a form, read through `utils/workout.js`.** A workout
    tracker is a dataset with `entryMode: 'workout'` and a `sport` (D-28,
    P8.5): no new collection, and its entries are form rows, so every form
    path (`addRow`, P8.3's split, metrics, challenges, XP) is its path too.
    Ask `isWorkout` (never the preset it came from, nor a column's name),
    take its words from `sportOf` (a sport the app doesn't know reads as a
    workout), its columns from `workoutColumns` and `orderedColumns`, and
    its row's line from `rowFigure`, which answers null for anything else so
    the caller keeps its own line and a plain form draws exactly as before.
    Moving time is typed and printed as a clock only through
    `isMovingField` (in `utils/dataset.js`); a swim's or a row's distance
    reads in m or yd through `units.js`, the sport's and not a pin (an
    owner's own pin reads only for them, D-25). `entryMode` is fixed
    at create; the sport is editable and never changes a stored figure.
    `workout.js` imports only `scale.js`, `format.js`, `duration.js`,
    `figures.js` and `units.js`; the models above it (`trackerMetrics.js`,
    `dataset.js`, `trackerForm.js`, `constants/onboardingPresets.js` and the
    screens' models) import it, never the reverse, and `units.js` keeps its
    own copy of the sports' distance units (`SPORT_DISTANCE_UNITS`) rather
    than import it. It is frozen with the rule 11 cores (`check-workouts`).
15. **A route is written only as `utils/route.js` stores it** (D-28, P8.6).
    A workout keeps no route until its owner turns routes on
    (`routes.visibility`, `workout.js#routesOf`; `fieldPrivacy.js#routeVisibility`
    is the effective setting, null in a space). The one producer of a
    route a record holds is `route.js#storedRoute`: Public is `{ polyline,
    trimmed: 500 }`, cut 500 m from each end along the path and as the
    crow flies, and A private space is `{ polyline }`, only ever in the
    row's part, never the entry (`fieldPrivacy.js#splitRow` places it,
    `trackerStore#importWorkouts` writes it, `refusesEntryRoute` is the
    backstop at enqueue). The full track (every point, its time, its heart
    rate) lives only in memory while a file is read, in the worker
    (`services/routeParse.worker.js`): never the store, the outbox, the
    snapshot, localStorage, a URL, a toast or a post. Every broadcast
    surface reads a route only through `broadcastRoute` (the public
    entry's, routes Public in effect and trimmed), the OG card only through
    `og.js#ogRouteParam`, and the owner's screens through `routeOf`. A
    route is drawn only by `ui/charts/RouteLine` (through
    `screens/shared/RouteFigure.jsx`): an SVG line, no map, nothing
    fetched. `route.js` is pure (its only import is `tid.js`, so the edge's
    `api/og.js` imports it too) and frozen with the rule 11 cores
    (`check-routes`), and so is `routeParse.js`, the readers (`parseGpx`,
    `parseFit`, `summarise`, `sourceIdOf`, `previewWorkouts`; its only import
    `route.js`), which only the import imports (the worker, its fallback in
    `services/routeFiles.js`, and `workoutImport.js` for a file's line,
    `fileProblemLine`), so the app's first chunk never carries them. The public trim never trusts one fix
    for the door: it drops the bad fixes at either end (`despike`), reads the
    points in time order and cuts until the line is 500 m as the crow flies
    from every point of the first and last 10 points and 30 s.
16. **Another app's records are built only in `utils/library.js` and, for
    coffee, `utils/coffeeEdit.js`, and written only through
    `services/libraryService.js`** (D-31, P10; D-82, P56).
    Bookhive's, Popfeed's and Arabica's records are theirs: a sheet never
    writes a field by hand. Coffee's planners (`planBrewSave`, `planBeanSave`,
    `planGearSave`, `planRemove`) each return a list of writes, and a field
    nobody changed goes back exactly as it was stored: Arabica keeps a
    temperature in either unit and a dose in whole grams, so reading one and
    writing it again is not always the same number. `library.js` builds each one from the record as read
    (a book's `bookRecord`; a film's log, review and list items inside the
    plan of its writes, `planFilmSave`, `planFilmDelete`,
    `planUnwatchlist`; a missing system list's `listRecord`), changing only
    what the sheet edits and keeping every field it doesn't know, and never
    invents an id (a book's `hiveId` comes from Bookhive's search).
    `libraryService.runOps` writes them over the network, never the outbox,
    in order, each put and delete with `swapRecord` (new records alone in one
    commit), taking back the records it created when a later write fails. The
    version an edit names is the one its form was made from, never one read
    behind the open sheet, so the host refuses a save that would write over
    what the other app changed; `state/libraryStore.js#saveLibrary` shows
    what the host says it wrote, an edit that landed before a later write
    failed included, and reads them again behind it (before it
    lets go, when a write failed or an answer doesn't say), and the count
    follows from both (`syncLibraryCount`, which hands the sync the records'
    values, never the rows; a save's own count is of the days it changed
    alone, since the records held may be hours old and a load have counted
    more since). A save waits until the records are read whole (rule 9: find
    before create, one record per book, one list item per film per list).
    Nothing here goes into a space (the records are public in their app), and
    writing needs the step-up grant (`useWriteAccess`), asked for in the
    sheet.
17. **An account whose data is being deleted is the run's alone** (D-32,
    `docs/design/account-deletion.md` §7). Whatever writes, queues, sends or
    reads something of an account asks `state/deletionStore.js#mayWrite(did)`
    first (`mayWriteHere` in a store), and again after an `await`. A no means
    do nothing, and say nothing. And whoever adds
    - **a collection** gives it a place in
      `utils/accountDeletion.js#DELETION_STEPS`: what names another record
      goes before it;
    - **a storage key** (local, session, a database or a cache) puts it in
      `accountDeletion.js#DEVICE_KEYS`, with whose it is;
    - **a space type** gives it a rule in `SPACE_RULES`;
    - **a table** puts it in `backend/scripts/account-tables.mjs`, in the
      contract's §3.2, and in the function that deletes an account (the newest
      migration that has it).

    `check-account-deletion` and the backend's `npm run check` fail until it
    is done.
18. **A health tracker is never given a visibility nobody picked** (D-35).
    Whatever makes a tracker asks `utils/healthData.js` first
    (`isHealthDraft`, `isHealthRecord`, `healthAsks`), and where nobody can be
    asked it is Off your profile. The account's default is read through
    `healthData.js#startsAs` (`trackerStore#getDefaultVisibility`), never from
    the preferences record itself. A stored record with no `visibility` still
    reads as Off your profile: the default is only for what is being made.
19. **What the free limits leave out is read only** (D-43). `utils/limits.js`
    holds the rules and every word; the store applies them in `set()`, marking a
    tracker or a board past a limit with `overLimit` beside its `value`, never
    in the record (an export strips it). A screen asks
    `limits.js#isReadOnly(tracker)` where it means "takes no log, isn't asked
    about, doesn't sync", and tests `archivedAt` alone where it means archived.
    Whatever makes a tracker or a board reads what room is left (`useRoom()`)
    before anything is filled in, handles a null from `createTracker` and
    `createDashboard` and an `{ ok: false }` from `toggleArchive`, and offers
    `app/overlays.js#openSupport`. Archiving, deleting, exporting and joining
    someone else's challenge are never refused.
20. **A key and a command are declared once, and the palette costs the
    first load nothing** (D-49). `utils/shortcuts.js` lists every key with
    its words: a binding takes its key from there (`GO_KEYS`,
    `TRACKER_KEYS`) or is listed there by hand, and the Keyboard shortcuts
    sheet draws that list, so a key that is bound and not listed is a bug
    (`check-palette` holds the two places' keys to `nav.js#PLACE_PATHS`).
    A new single-character key goes through `app/keyboard.js`, never a
    listener of a screen's own, so D-17's setting turns it off. What Search
    and commands lists is `utils/palette.js#paletteItems` (pure): a new
    thing to find or make is a row there, with a `run` that
    `app/commands.js#runCommand` knows, and nothing that deletes, archives
    or signs out is ever a row. The shell imports neither file: it opens
    the palette through `app/overlays.js` and reads only the few words it
    draws from `shortcuts.js`, so the model, the runner and the sheets
    load with the palette's chunk. The palette reads what the device
    holds; the one thing it asks the network for is a people search, and
    only for a search that asks for people (`isPeopleQuery`).
21. **The private space is asked for, never assumed** (D-50). Whatever keeps
    something new there asks `spaceStore#personalKeeps` (a screen,
    `hooks/usePersonalKeeps.js`) first and does what it did before where the
    answer is no. Settings are read from `state.settings` and check-ins from
    `state.checkins`, where the public and the private record are one, never
    from `state.preferences` or `state.checkinSetup`. Nothing takes a setting's
    absence for a choice until `settingsSettled()`. What others can see is made
    of `publicOccurrences` only.
22. **A trend is worked out for its reader, and never stored** (D-51). What a
    chart with an axis draws comes from `utils/trend.js`, `insights.js` or
    `challengeLines.js` (pure; `check-insights`), never from a sum a screen
    makes itself. Whatever draws someone else's figures passes `viewer: true`
    (`trendBasis`, `trendModel`, `weekdayModel`, `monthShades`), so a private
    column is never read and a value kept off a profile is left out; only the
    owner's own screens read the joined rows, and a trend over a private
    column waits for the private parts (`trendReadsPrivate`,
    `usePrivatePartsHold`) rather than draw the public part as the whole.
    Nothing these models work out is written anywhere: not a record, not the
    snapshot, not the index. The one exception is named, Keep on a board,
    which writes a board's chart as any chart is written (D-4). A read that
    failed or stopped short is said (rule 9): no bar at zero, no flat line,
    and a challenge's line only for someone whose days were read. Insights is
    never a public page. The primitives take a `drawKey`, and a chart draws
    in again only when it changes; all of their motion multiplies by
    `--motion-slide`, so it is still under reduced motion.
23. **A figure is a whole number before it is written.** atproto has no
    float, and a host takes only an integer up to 2^53: a decimal is
    `toStored(real, scale)` with its scale beside it (`utils/scale.js`), and
    no lexicon may say `float` or `number` (`npm run lint:lexicons`). A store
    action that puts a figure it was given asks `refuseFigures(record)`
    before its `set()` and answers as it does for any refusal
    (`{ ok: false }`, null from a create, `false` from `updateTracker` and
    `updateChallenge`), so nothing is on screen that isn't saved; whoever
    calls one stops there, since the toast has said why. Behind them the
    queue takes no write holding a number a host would refuse
    (`enqueueOps`). `check-whole-numbers` types fractions into every form
    that builds a record, and `check-sync`'s fake host refuses what a real
    one does.
24. **A tile has one model, and a pick changes only its picture** (D-58).
    What a tracker starts with is `boardTiles.js#tileModel`; what its owner
    picked over it is `tileViews.js#drawnTile`, which every screen of your
    own trackers asks (the board, the sheet, a tracker's settings and New
    tracker's preview), and `shared/TilePicture.jsx` draws either. A new
    picture goes into `TILE_VIEWS`, the lexicons' `knownValues` (the lint and
    `check-tile-views` hold the two together) and `picture()`, which answers
    null where the tracker can't be drawn so: the default is drawn then, and
    the sheet doesn't offer it. The landing keeps `tileModel`, so its chunk
    carries none of this. A yes or no to do so many times a period has one
    more model under both: `utils/timesGoal.js` says where the period stands
    (D-74), and its tile, its page, its rows and the check-in's card all ask it,
    so none of them counts for itself.
25. **Feedback is userinput.app's records, built in one place and never
    queued** (D-61; rule 16 for a second app). An `app.userinput.*` record
    is built only by `utils/feedback.js` and written only through
    `services/feedbackService.js`, over the network, through the store's
    `act`: never the outbox, and nothing of the board is kept on the
    device (no snapshot row, no storage key, so Delete account's lists
    have nothing to name). A status, a pin, a hide, a lock and a member
    record count only from the board's owner and the moderators the owner
    named (`moderationOf`, `moderatorsOf`): never read one from an index,
    where anyone's would be found, only from those repos. The store
    refuses a moderator's write from anyone else before it is sent, and a
    screen offers it only on `useFeedback().role`. Permission to write is
    asked at the first write (`useAllowGate`), never at sign-in. The
    shell imports none of it: the screens and the form are lazy, the
    palette's rows are data, and `check-feedback` holds the list of files
    that must not import the store, the service or the model. A failed
    read is never an empty board (rule 9).
26. **A time of day is put into words in one place** (D-64):
    `utils/timeOfDay.js`, `clockTime(x)` for one and `clockSpan(a, b)` for two
    said together. The store keeps the reader's format there, as it keeps the
    units viewer, so nothing is passed down; a memo that words a time names
    `useReader()`. What is stored, typed or exported stays `'HH:MM'` or ISO.
    `check-time-format` fails when another file under `src/` words one.
27. **Updates are standard.site's records, in the app's own account** (D-68;
    rule 16 for a third app). A `site.standard.*` record is built only by
    `utils/newsEdit.js` and written only through `state/newsWriter.js` and
    `services/newsService.js`, over the network, never the outbox, always in
    `NEWS_OWNER_DID`'s repo with that account's own sign-in
    (`oauthClient.agentFor(did)`, which is null where it isn't signed in on
    this device, and is for nothing else). A screen offers a write only on
    `useNewsWriter()`. The shell loads `utils/news.js` and
    `state/newsStore.js`, for Notifications, and nothing else of it: how one
    is written, its words and the Markdown reader come with the screens
    (`check-news` holds the list of files that may import them). Its text is
    somebody's typing: draw it only through `screens/news/Markdown.jsx`, which
    makes elements from data and never HTML, and lets a link through only by
    `markdown.js#safeHref`.
28. **A connection may count other people's records** (D-69): one with a
    `linkPath` counts the records that name its owner. Ask
    `utils/linkSources.js#isLinked(connection)` before reading, wording or
    comparing a source by its collection alone, and pass the whole connection
    to `knownSource`, `sourceOf` and `trackerPage.js#sourceName`: New followers
    and New follows name the same collection. Two connections read the same
    records only when `sourceKey` agrees. Who they name is never stored. The
    index is asked only through `services/linkIndex.js`, which throws on a
    failure (rule 9), and only for what the person asked to count or to see:
    nothing asks it at a launch with no such tracker. A new question to it goes
    into the privacy policy first.
29. **What opens on Bluesky opens through `app/bluesky.js#openOnBluesky`**
    (D-72), never a `bsky.app` address written in a screen: it goes to the app
    the account picked, or opens the list. A control that calls it reads
    `hooks/useBskyApp.js` for its words, which also loads what makes the
    address, since a browser opens a window only inside the press. The list is
    `constants/bskyApps.js` alone, and `@aturi.to/waypoints` is imported only
    by `utils/bskyLinks.js` and `screens/bluesky/marks.js`, both behind
    `loadChunk`: together they are 60 kB nothing else needs.
    `check-bsky-apps` holds all three.
30. **What inviting earns is the server's to say, and an invite's address has one
    maker** (D-78). No screen has a number of friends or months of its own: each
    asks `hooks/useInvites.js`, which passes on the supporter status's `invites`
    or null, and null says nothing about earning. The words are
    `utils/invites.js`. An invite's address is made by
    `utils/inviteLink.js#invitePath` alone, and every way to invite opens
    `app/overlays.js#openInvite`, so no second sheet or share button makes one.
    Who sent an invite is somebody's typing until their account is found: print
    a name only from `useInviter` (a visitor) or `useReferralInvite` (signed in).
31. **A condition may have more than one value** (D-79): `orEquals`, any of which
    will do. Read a filter's values through `connection.js#valuesOf`, never
    `equals` alone, and keep `orEquals` through any edit. Which publications a
    tracker counts is such a condition, built and read only by
    `utils/publications.js`; whatever makes a tracker or a challenge for somebody
    else takes it out (`withoutPublications`), since no article of theirs is in
    the first owner's publications. `check-connection` holds both.
32. **A tile is moved where its group keeps its order** (D-80):
    `screens/trackers/moveTile.js` writes an area's members, the order a
    check-in asks in, or, for the trackers in neither, `position` on the
    trackers themselves. Nothing else writes `position`, and it is read only
    through `trackerOrder.js#byPosition`, so a list of trackers that should be
    in their owner's order takes it from `boardGroups.js`. Whatever can be
    dragged can be moved without dragging too.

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
  settings, a challenge, an entry, and a folder to its area page
  (`screens/area/`; someone else's to their profile)),
  `/activity/:did/:rkey`, `/trackers/new`, `/settings` (Stripe's return),
  `/sign-in` and `/create-account` (signed in, both go to `/`), the `/s`
  share route (served by `api/share.js` before the app loads) and `?ref=`
  capture. There is no OAuth callback path: the backend returns to the
  address the sign-in gave it (by default the page it started from) with
  `session` and `did` added (`oauth-client-backend.js#signIn`). That address
  carries a one-time nonce (`?signin=`) the browser kept when the sign-in
  started, and `initialize()` takes the session only with it, so a link
  carrying `?session=&did=` alone signs nobody in. Legacy paths
  (`/feed`, `/challenges`, `/insights` (to Insights, `/trackers/insights`,
  D-51), `/log`, …) redirect (`routes.jsx` `REDIRECTS`); any other unknown
  path is Not found.
- `app/nav.js` exports the paths and the `open*` movers, which navigate
  through the `navigate()` that `app/effects/RouterBridge.jsx` registers in
  `state/router.js`, so a store callback or a toast's action can move.
  `goBack` and `useBack` are the way out of a sub-page: back in history when
  the app pushed the page, else replace it with the parent, so a page opened
  cold from a shared link still leads into the app. A page under You is
  reached from several pages, so its way back also says where it goes
  (`hooks/useYouBack.js`: the page the link named, else "Back"), and one
  that Home's own page opened stays in Home, its tab lit, until you go back
  (`nav.js#placeOf`, which the shell asks in place of `tabForPath`; spec
  §10.51). A page that deletes its
  own record leaves by `useLeaveRecord(uri, fallback)`: back past every page
  of that record (`state/router.js#getTrail`), so Back never opens one that is
  gone, and the delete runs once the page has gone. The one legacy opener
  the store still calls, `openBskyCompose`, stays in `state/uiStore.js`
  (rule 10). The other legacy names (`openDetail`, `openHistory`,
  `openChallengeDetail`, `openUserProfile`, `closeSheet`) are kept as aliases
  in `nav.js`; nothing imports them now.
- Flows (a check-in and its summary, New tracker, New challenge and New
  group: `FOCUS_ROUTES`) use `FocusLayout`, and so do first run, the step that
  asks an account to accept the terms (D-40) and a deletion that is going on
  or done, which the gate draws. `nav.js#flowOf` names the flow routes, so for someone who may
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
  page; cold without one, a phone's "What is Ethogram?" link to the
  landing and nothing on desktop. Every "did the app push this?" test goes
  through `nav.js#isPushed` (the key isn't `'default'` and the state isn't
  `FIRST_OF_VISIT`): a cold Back's replace carries that state, so the parent
  it puts in place is still the visit's first page, and so does a profile's
  tab press signed out (a replace too, so Back never steps through the
  tabs) on a page that wasn't pushed. The three flows (`NewTracker`,
  `NewGroup`, `NewChallenge`) ask it too, though no such replace lands on a
  flow.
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
  once; `screens.jsx#preloadScreens` loads the others ahead once the first
  screen's own code is here (so they never share the line with it), three at
  a time, the places first. Signed in that is every screen; a visitor gets
  the ways in, the landing and the legal pages, and at a public page the
  other public ones (`gate.js#screensAhead`). A loaded screen's `lazy()`
  draws in the same render (`screenReady`). A flow whose steps live in state (first run, Start
  something together) moves them with `stepTransition(direction, update)`;
  the step's container carries `data-step`. The boot screen the launch
  update gate held gives way to the app through `revealTransition` (kind
  `reveal`), driven by `app/useBootReveal.js`, which keeps the drawn phase
  booting until the words have gone and the next screen's code is loaded
  (`gate.js#drawnPhase`; data-map §5.5). A splash that is showing when the
  gate leaves booting (`app/splash.js#splashShowing`) gives way the same
  way. Nothing runs under reduced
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
(`openLogSheet`, `screens/log/LogSheet.jsx`), the sheet behind the tab bar's
plus (`openAddSheet`, `screens/add/AddSheet.jsx`, D-76), the report sheet (`openReport`,
`screens/moderation/ReportSheet.jsx`), a moderator's confirm (`openModerate`,
`screens/moderation/ModerateSheet.jsx`, D-66), a workout's import sheet
(`openImportSheet`, `screens/tracker/workout/ImportSheet.jsx`, P8.6), the
Accounts sheet (`openAccounts`, `screens/accounts/AccountsSheet.jsx`, P9.1),
who can see a health tracker about to be copied (`askWhoCanSee`,
`screens/shared/WhoCanSeeSheet.jsx`, D-35),
the question before a trip to another site would lose a change (`leave`,
`screens/accounts/LeaveSheet.jsx`, asked for through
`state/uiStore.js#askToLeave`, since a hook never imports the app),
Search and commands (`openPalette`, `screens/palette/Palette.jsx`), its
Keyboard shortcuts (`openShortcuts`, `ShortcutsSheet.jsx`), New area and New
board opened from anywhere (`openNewArea`, `openNewBoard`: the sheets
Trackers and the board draw themselves, D-49), the feedback form
(`openFeedbackForm({ uri })`, `screens/feedback/FeedbackSheet.jsx`, D-61),
the Bluesky apps (`openBskyApps(target)`, or with no target the setting,
`screens/bluesky/AppSheet.jsx`, D-72)
and the Bluesky composer (`app/Composer.jsx`). The store asks for the composer through
`state/uiStore.js#openBskyCompose` (rule 10); one that arrives during a
check-in or over another overlay is held until nothing holds it
(`holdsCompose`). Each overlay sits in an error boundary, so one that fails to
load or draw closes with a toast instead of taking the page to its error. An
overlay holding a draft calls `setOverlayBusy`, which defers a pending app
update (the import sheet too, while it holds workouts read from files).
Local sheets (adding people to a group, a screen's own confirm) are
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
`log` logs, `report` is sent as you, `import` writes workouts, `accounts`
switches from the account you're in, `palette` lists what is yours,
`newArea` and `newBoard` write; the list of keys, `shortcuts`, writes
nothing and isn't one;
`app/overlays.js#OVERLAY_NEEDS_ACCOUNT`) never open: `OverlayHost` closes one at
once, before it draws, so a stray control can't put a sheet over a page that
writes nothing. A sheet drawn without its overlay's id finds its own by kind
and payload (`findOverlay(kind, same, { taken })`, as the import sheet does
to say when it is busy). Behind it the store refuses every mutation with no account
(data-map §5.7).

## Verification

- `npm run build` must pass.
- The check scripts that cover what you touched pass (`node
  scripts/check-*.mjs`: the check-in, its flow and setup, the shell, Home,
  Trackers, the tracker models and form, Friends, groups, the social models,
  the glyphs and the rest, by name).
- `node scripts/design/check-tokens.mjs`: contrast of every declared token
  pair in both themes, no hex in `src/` outside `tokens.css`, rule 1's
  imports, no import of the deleted legacy UI from `app/`, `screens/` or
  `main.jsx`, every `var()` defined, and `index.html`'s pre-paint script and
  theme-color metas.
- `node scripts/design/check-selectors.mjs`: no `:has()` rule whose last
  part names nothing (a bare pseudo-class, `*`, a tag), which makes the
  browser restyle the whole page at nearly every tap. Put the state on the
  element as a class instead.
- `node scripts/design/check-controls.mjs` and
  `scripts/design/shoot-gallery.mjs` for the primitives (`src/ui/README.md`,
  Checks).
- The preview harness (`scripts/preview/shoot.mjs`, flags in
  `scripts/preview/README.md`) shoots each screen at phone and desktop sizes
  in light and dark; compare with `docs/design/artboards/png/`. For a
  screen's accessibility add `--axe` (axe-core's WCAG A and AA rules, a
  violation fails the run), `--aria` (the accessibility tree) and
  `--focus-walk` (a Tab walk: a stop with no ring, covered or off-screen, or
  a keyboard trap fails it), then `scripts/preview/a11y-report.mjs <dir>`
  gathers the files into one report. axe-core is optional, outside
  `package.json`: `npm i --no-save --no-package-lock axe-core`.
