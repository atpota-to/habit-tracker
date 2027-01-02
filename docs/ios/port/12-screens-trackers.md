# 12 · Port spec: Trackers, a tracker's page, its settings, New tracker and boards

Scope of this file (the "trackers" slice of the native port):

| Web source | What it is | iOS home |
|---|---|---|
| `src/screens/trackers/*` | Trackers list (D4), board (D5, DD3), grouped by area with New area (D-27), the List / Board switch, the board inspector | `ios/Tracker/Screens/Trackers/` |
| `src/screens/area/*` | an area's page (P8.4, D-27): its trackers and challenges, Edit, Add, Edit details, Delete area | `ios/Tracker/Screens/Area/` |
| `src/screens/boards/*` | custom boards (dashboards, D-4): the board picker, New board, Rename, Delete, charts on a board, Arrange, the chart sheet | `ios/Tracker/Screens/Boards/` |
| `src/screens/tracker/*.jsx` | a tracker's page (D6), its body (shared with the inspector), its metric tiles (P8.2), a workout's parts (P8.5), the foot, history, photos, someone else's tracker | `ios/Tracker/Screens/Tracker/` |
| `src/screens/tracker/workout/*` | a workout's Import from a file (P8.6): the import sheet | `ios/Tracker/Screens/Tracker/Workout/` |
| `src/screens/library/*` | Books and films (P10, D-31): a library tracker's shelf or diary, its From another app section, New tracker's fields and the sheets. **14's**, not this file's (14 §6 to §9); this file only says where the page, the inspector, settings and New tracker draw them (§7.3, §10.9, §11.4) | `ios/Tracker/Screens/Tracker/Library/` (14 §3.1) |
| `src/screens/tracker/time/*` | a timer's page parts: the running clock, double stops, the week by category, today's sessions, the foot | `ios/Tracker/Screens/Tracker/Time/` |
| `src/screens/tracker/journal/*` | a list tracker's journal, the photo viewer, the delete-with-photos question | `ios/Tracker/Screens/Tracker/Journal/` |
| `src/screens/tracker/project/*` | a project's steps, the steps editor, linking a step to a tracker | `ios/Tracker/Screens/Tracker/Project/` |
| `src/screens/tracker/game/*` | a game's match in play, scorecard, cricket board, record, head to head, the match sheet | `ios/Tracker/Screens/Tracker/Game/` |
| `src/screens/tracker/TrackerSettings.jsx`, `settings/*` | a tracker's settings (every section: Metrics (P8.2), a workout's columns and Routes (P8.5, P8.6), Measures (P8.1), a column's Who can see it (P8.3), Areas (P8.4)) and the shared field rows | `ios/Tracker/Screens/TrackerSettings/` |
| `src/screens/create/*` | New tracker: four steps (D7 to D10, DD4) or one page (A workout's sport since P8.5), and the live preview | `ios/Tracker/Screens/Create/` |
| `src/screens/tracker/TrackerSkeleton.jsx`, `focusRow.js` | a tracker's page in its own shape while it loads; focus after "Show older" | `ios/Tracker/Screens/Tracker/` |
| `src/screens/shared/LoadNotice.jsx`, `MissingRecord.jsx` | the line for a load that failed over what still shows (`loadNotice`), and the card for one of your records that isn't here (`TryAgainButton`, `useRefusedCard`, `madeState`, `FAILED_LINE`) (§1.5) | `ios/Tracker/Screens/Shared/` (`TrackerGlyph.jsx` there is 11's `TrackerGlyphView`, unchanged) |
| `src/screens/shared/OrderList.jsx` | a list while its order is changed: a project's steps, a time tracker's categories (§8.3) | `ios/Tracker/Screens/Shared/OrderList.swift` |
| `src/screens/shared/RouteFigure.jsx` | a workout's route drawn from its polyline (P8.6), over 10's `RouteLine` (§7.12) | `ios/Tracker/Screens/Shared/` |
| `src/ui/charts/*` | the chart primitives (screen-level contract only; the primitive spec is `10-design-system.md` §9.8) | `ios/Tracker/DesignSystem/Charts/` |
| hooks | `useTrackersView`, `useTrackerGroups`, `useArea`, `useRemoteEntries`, `useOneTap`, `useTrackerClock`, `useArmedClock`, `useMinute`, `useDashboardBoard`, `useTrackerDraft`, `useCreateTracker`, `useTrackerSettings`, `useTrackerSettingsPreview`, `useTrackerSettingsReveal`, `useGoalForm`, `useConnectionForm`, `useConnectionEditor`, `useProjectSteps`, `useGameMatch`, `useCricketTurn`, `useJournalPhotos` (`usePhotoUrl`), `useImageDrafts`, `useTimeCategoryFit`, `useStableRowIds`, `useRemoteRecord`, `useSpaceRecord`, `useWakeLock`; as consumers: `useRecordUriState` (11), `useOwnRecords` (05's `ownRecordsState`), `useSignedOut` (11's `isSignedOut`), `useBlockedBy` (13), `useLoadErrorCard` (11's `LoadErrorCenter`), `useDocumentTitle` (the navigation title, not ported as a tab title), `usePrivatePartsHold`, `useRouteHold` and `usePrivateInputLocks` (08), `useWorkoutImport` (09), `useAreaPartsState` and `usePartsState` (02), `useChallengeList` (13) | view models in the app target; every pure rule in TrackerKit (§13) |

This file follows the web at `7ad3c23` (main is `d56a583`, which is
`7ad3c23` plus #179, 09's GPX scanner, a change none of this file's web
files take: 00's Web baseline). The pace toward a goal
(P9.2, P9.3, D-30) reaches these screens as: the head's `Since {day}`, its
pace note and the bar's mark (§7.6); the page's Pace and Checkpoints, with
Start again and Add (§7.14); the pace on a row and a tile (§2.5, §4.4); the
Goal section's plan, Counts, By when and Checkpoints (§10.6, "The plan");
and the checkpoint blockers on Save and New tracker's goal step (§10.11,
§11.5). Its pure rules are 04's `GoalPace` (04 §2.21, §3.12) and 05's page
models (05 §2.5.2, §2.5.14, §2.13).

Books and films (P10, D-31) reach these screens as: a library's row,
tile and one tap (§2.5, §4.4), the inspector's compact body (§4.6), the
page's head, shelf or diary and foot (§7.3, §7.4, §7.6), `Kept in` in
About (§7.3.2), someone else's (§9.3), settings' From another app as 14's
`LibrarySectionView` (§10.9) and New tracker's two kinds and fields
(§11.3 to §11.7). Their own screens, words and models are 14's (14 §2,
§3, §6 to §9). The scroll edges (spec §5 "Scroll edges", §10.35) are 10's
(10 §6.5), placed here in §7.2, §8.4, §10.3 and §11.2.

Read with: `docs/design/spec.md` (binding: §2, §4, §5 Tile/TrackerRow/
Inspector, §6 the Trackers and New tracker rows and "Signed-out public
pages", §7 copy, §8, §10, in particular §10 item 5 "States not drawn"),
`docs/design/data-map.md` (§1.4 tracker shape, §2.2 to §2.13, §2.19 to §2.21,
§6.5 to §6.8), `docs/design/decisions.md` (D-4 boards, D-6 default
visibility, D-8 the not-encrypted sentence (decided), D-13 folders, D-15 the
check-in is optional, D-20 copies, D-22 read-only public pages signed out,
D-24 and D-25 units, D-26 metrics and private fields, D-27 areas, D-28
workouts and routes, D-30 pace toward a goal, D-31 books and films),
spec.md §5 "Scroll edges", §6 "Areas",
"Metrics", "Private fields", "Workouts", "Routes", "Pace toward a
goal" and "Books and films", §7 "Pace words", and §10.29 to §10.31 and
§10.33 to §10.35 (the Phase 8, P9.2 and P10 screens have no artboard:
§2.4, §3, §7.3, §7.11 to §7.14, §8.7, §9.3 and the Phase 8, P9.2 and P10
parts of §2.5, §4.4, §4.6, §7.4, §7.6, §10 and §11 (§10.4 to §10.6.1,
§10.8 to §10.11, §11.3 to §11.7) are specified from the JSX and spec.md,
and say so; the preview's `--variant pace` is P9.2's picture and
`--variant library` P10's),
the artboards D4, D4b, D5, D6, D7, D8, D9, D10,
DD3, DD3-phone, DD4, DD4-phone (`docs/design/artboards/png/`), and the
sibling port files: `10-design-system.md` (every primitive named below:
`TrackerRow`, `Tile`, `Board`, `InspectorPanel`, `SolidHero`, `SectionBlock`,
`ListRow`, `ConceptDisclosure`, `SelectMenu`, `Segmented`, `ChoiceCard`,
`Swatches`, `ConceptField`, `ConceptTextArea`, `ConceptStepper`, `PickGroup`,
`ChipRadioGroup`, `PrivacyNote`, `EmptyState`, `SheetScaffold`, `MoreMenu`,
the charts, the scroll edges), `11-screens-home-checkin.md` (the shell,
`AppRouter`, `OverlayCenter.openLogSheet`, the log sheet, toasts,
`TrackerGlyph`, the running clock strip) and `14-books-and-films.md` (P10's own screens and
the `Library` model this file calls).

Conventions (as in file 11):

- **Strings in `code font` or “quotes” are normative copy.** Keep the curly
  apostrophe `’` and curly quotes `“ ”` exactly where the web has them (the
  web mixes straight `'` and curly `’` in a few strings; where it does, this
  file prints what the web prints, and the port may normalise to `’`). No
  em dashes, no exclamation marks. `{name}` marks an interpolation; `{n}`
  a number; `{unit}` a unit word.
- "Phone" means compact horizontal size class (iPhone, Slide Over, narrow
  Split View). "iPad" means regular width: the port of the web's ≥1000px
  desktop (sidebar, inspector, rails, centred dialogs). Decide by
  `horizontalSizeClass`, never device idiom.
- "Store" is TrackerKit's `@MainActor @Observable TrackerStore`; actions keep
  the web names in lowerCamelCase (`logNumber`, `stepCounter`, `tapToggle`,
  `toggleMilestone`, `createFolder`, …). Every write is optimistic and
  offline-first unless marked NET.
- A11y: the web's ARIA translated per file 10 §8.1 (`aria-current` →
  `.isSelected`, `aria-pressed` → `.isToggle` + `.isSelected`, `role=status`
  → an `AccessibilityNotification.Announcement`, headings → `.isHeader`,
  `aria-disabled` buttons stay focusable and say why: keep them enabled for
  VoiceOver with `.accessibilityHint` and make the action a no-op, never
  `.disabled(true)` where the web uses `aria-disabled`).
- A control's accessibility label starts with the words it shows, in the
  order they are drawn, and anything more follows them (spec §8, WCAG 2.5.3:
  `Add past session for {name}`, `Mark done: {name} today`). Where the web
  reads a drawn word plus hidden words as one run (`History, {name}`), the
  port sets that run as the element's `.accessibilityLabel`.
- Page titles: the web's tab title (`useHeadingTitle`, `useDocumentTitle`:
  `{h1 as a reader hears it} · Ethogram`) is not ported; its words are the
  screen's navigation title or the h1's accessibility label, as each section
  says.
- No text field takes focus on open and raises the keyboard unless the
  person's own tap brought it into being (the web's
  `utils/mobileAutofocus.js` blurs a keyboard field focused on mount on a
  touch device, and every iOS device is one; a field the web marks
  `data-tap-focus` is the exception: the board name, a new condition's
  Field). A sheet whose first field the web doesn't mark (the folder name,
  WhoSheet's opponent) opens with VoiceOver on its title; a field a tap
  opens in place (the Trackers search, a new quick pick) takes focus.
- Every screen works at Dynamic Type up to AX5 (rows stack past
  `.accessibility1`; `ViewThatFits` for the foot), in light and dark, and
  with Reduce Motion.
- Every "toast" below is `ToastCenter.push(message, tone:, ttl:, action:)`
  (file 11 §2.10; 00 §3.12's signature); `ttl` in seconds; an `action` is
  `ToastAction(label: "Undo", perform:)`. The ttl is what the call passes: a
  toast with an action stays up at least 8 s whatever it passes, and its
  clock stops while focus is in it (the web's `toastStore.ACTION_TTL` and
  `holdToast`; 02's `ToastCenter.actionTTL` and `hold(_:_:)`).
- 02's `createTracker`, `copyTracker`, `createFolder` and `createDashboard`
  return `RepoRecord?`: nil when there is no account (the JS returns
  null). Every "then open the copy / the new tracker" below happens only
  for a non-nil result.

**Contents**

1. Native architecture for this slice (files, routes, state, deep links,
   the shared state cards, an account change)
2. Trackers, the list (D4)
3. Areas: on the list, New area, and an area's page (D-13, D-27, P8.4)
4. Trackers, the board (D5, DD3) and the iPad inspector
5. Custom boards and their charts (D-4, P6.8)
6. The chart primitives at screen level (`src/ui/charts`)
7. A tracker's page (D6): head, body, foot, history, states, metric tiles,
   a workout's route, Import from a file
8. The substrates' page parts: time, list (journal), project, game, dataset, number,
   workout
9. Someone else's tracker (read only, Track this too), and any tracker
   signed out (D-22)
10. A tracker's settings (every section and row; Measures, Sport, Areas, a
    column's Who can see it, a workout's columns and Routes, Metrics)
11. New tracker (D7 to D10, DD4, one page; A workout and its sport) and
    the live preview
12. Native additions in this slice, and known issues
13. Logic that belongs in TrackerKit (pure, unit-testable)

---

## 1. Native architecture for this slice

### 1.1 Files (app target)

```
ios/Tracker/Screens/
  Trackers/
    TrackersScreen.swift          the Trackers tab root: header, List | Board switch, search; hosts
                                  TrackersListView or BoardView (one screen, view is state, §1.3)
    TrackersHeader.swift          title + Search + New (phone) / search field + switch (iPad)
    TrackersViewState.swift       @Observable: view (.list|.board), group (.checkin|.folder),
                                  query, boardKey, weekOffset, selection (iPad inspector)
    TrackersListView.swift        groups, folds, rows, archived, states (§2)
    TrackerListRow.swift          one TrackerRow bound to OneTapModel (§2.5)
    TrackersStateViews.swift      ListStateView: loading, error, empty, no match (§2.7)
    GroupSelect.swift             "Grouped by area ⌄" / "Group by Area ⌄" (and "… check-in"; area first, D-53)
    NewAreaSheet.swift            New area: Start from, then the area (§3.2); replaces
                                  FolderSheet.swift and FolderMenu.swift (gone at ddecb23)
    NewAreaViewModel.swift        binds TrackerKit's NewAreaDraft to the store: seedArea / createArea,
                                  then openArea (§3.2)
    BoardView.swift               the default board ("Your trackers") (§4)
    BoardTileView.swift           TileModel → Tile + chart (§4.4)
    BoardInspector.swift          iPad .inspector content (§4.6)
  Boards/
    BoardControls.swift           board picker, New board, the board ⋯ menu, its sheets (§5.2)
    BoardNameSheet.swift          New board / Rename the board
    DeleteBoardSheet.swift
    DashboardView.swift           one custom board: tools, charts grid, Arrange, empty states (§5.3)
    WidgetTileView.swift          a chart as a Tile (§5.4)
    ChartPicture.swift            line / bars / heatmap / split + the goal line; HeatmapView
    ArrangeList.swift             Move up / Move down / Edit (§5.5)
    ChartSheet.swift              Add a chart / Change the chart (§5.6)
    BoardUndo.swift               the one held "Removed {chart} · Undo" toast (undoToast.js)
  Area/
    AreaRouteView.swift           resolves the uri: Waiting / NotHere / someone else's → profile / the page (§3.3)
    AreaView.swift                the page: head, reading, members, Edit, lock lines (§3.4, §3.5)
    AreaViewModel.swift           port of useArea over the store and 08's rules (§3.4)
    AreaSheets.swift              AddToAreaSheet, AreaDetailsSheet, DeleteAreaSheet (§3.6)
  Shared/                         (11 owns TrackerGlyphView.swift and NotFoundView.swift here)
    LoadNoticeView.swift          the one line for a load that failed over what still shows (§1.5)
    MissingRecordView.swift       MissingRecordView, TryAgainButton, .refusedCard(uri:active:) (§1.5)
    RouteFigureView.swift         a workout's route: decode, project, RouteLine (§7.12)
  Tracker/
    TrackerRouteView.swift        resolves uri + suffix, signed in or out: Skeleton / Unresolved /
                                  Missing (failed, offline, gone, refused) / Remote / History / Page (§7.1)
    TrackerSkeleton.swift         the page's own shape while it loads (§7.10)
    TrackerPageView.swift         SolidHero + SolidPanel + body + foot (§7.2)
    TrackerBodyView.swift         the shared body (page and inspector, `compact`) (§7.3)
    RouteHeadView.swift           a workout's newest route under the head, or its placeholder (§7.12)
    MetricTilesView.swift         a tracker's metric tiles, or rows in the inspector (§7.11)
    GoalPlanView.swift            a goal's Pace and Checkpoints, with Start again and Add (§7.14)
    WorkoutPartsView.swift        a workout's Best (§8.7)
    TrackerFigure.swift           the inspector's figure (DD3), its bar marked where the pace stands
    MonthSection.swift            MonthGrid + month navigation
    AboutRows.swift               Asked in · Goal · Finish by · Counts (or Kept in, a library) ·
                                  Who can see it
    TrackerFootView.swift         main action + quick pick, or the reason (§7.4)
    HistorySection.swift          History / Recent / See all; HistoryList; FullHistoryView (§7.5)
    EntryImagesView.swift         photo thumbnails with alt text standing in
    RemoteTrackerView.swift       someone else's tracker (§9), and any tracker signed out (§9.4)
    RemoteTrackerViewModel.swift  the public read (useRemoteRecord), the space read (useSpaceRecord),
                                  the block read, the copy state, and its entries for the metric
                                  tiles (useRemoteEntries) (§9.1, §9.3)
    RemoteEntriesReader.swift     port of useRemoteEntries (§9.1)
    Time/       TimeTopView.swift (RunningHere, elsewhere line), TimeConflicts.swift,
                ReconcileCard.swift, TimePartsView.swift, TimeFootView.swift
    Journal/    JournalView.swift, JournalEntryRow.swift, PhotoViewerSheet.swift,
                DeletePhotosSheet.swift
    Project/    ProjectStepsView.swift, StepEditRow.swift, AddStepField.swift, LinkStepSheet.swift
    Game/       GameTopView.swift, GamePartsView.swift, GameFootView.swift (+ WhoSheet, EndSheet),
                ScorecardView.swift (Totals, RoundsTable, RoundForm, RoundSheet),
                CricketBoardView.swift, MatchSheet.swift
    Workout/    ImportSheet.swift (the view, §7.13), beside 09's WorkoutImportViewModel.swift
                (its state, C-186)
    Library/    14's (14 §3.1, web `src/screens/library/*`, P10, D-31): LibraryPartsView (the
                shelf, or the diary and watchlist), LibrarySectionView, LibraryDraftFields,
                CoverView and the sheets. 12 places three of them: LibraryPartsView in the body
                and the iPad rail (§7.3, §7.5), LibrarySectionView in settings (§10.9),
                LibraryDraftFields in New tracker (§11.4)
  TrackerSettings/
    TrackerSettingsView.swift     route, states, sections, Save bar, leave guards (§10)
    SettingsSections.swift        DetailsSection, InputSection, GoalSection, CheckinsSection
    DetailsFields.swift  InputFields.swift  GoalFields.swift  WhoFields.swift
                                  (ddecb23: SportField; MeasuresSelect, MeasuredUnit and
                                  MeasureOffer in FieldsEditor; ColumnVisibility, RoutesChoice
                                  and the Areas FolderChoice in WhoFields)
    GoalPlanFields.swift          a goal's plan inside GoalFields' Reach card: Counts, By when,
                                  Checkpoints (§10.6, "The plan"; P9.2)
    SharingSection.swift  ConnectionSection.swift  ConnectionFields.swift  MoreSection.swift
    CategoryEditor.swift  WordsEditor.swift  PicksEditor.swift  StepsEditor.swift
    FieldsEditor.swift  GameEditor.swift
    MetricsSection.swift          the Metrics section and its editor: rows, open row, target (§10.6.1)
    WorkoutEditor.swift           a workout's columns, each column's Unit and Who can see it,
                                  Routes (§10.5.6)
  Create/
    NewTrackerFlow.swift          the flow container (FocusScreen), steps, one page (§11)
    KindStepView.swift  DetailsStepView.swift  GoalStepView.swift  WhoStepView.swift
                                  (ddecb23: SportGrid in KindStepView, shared with the one
                                  page; ColumnsFollowNote in WhoStepView)
    OnePageView.swift   CreateStepList.swift (iPad left column)
    TrackerPreview.swift          "How it will look" (check-in card, list row, board tile)
```

View models (app target, `@MainActor @Observable`, one per screen, thin
wrappers that read `TrackerStore` and call TrackerKit's pure models):
`TrackersListModel`, `BoardModel`, `DashboardModel`, `ChartDraftModel`,
`TrackerPageModel`, `TimeTrackerModel`, `JournalModel`, `ProjectStepsModel`
(port of `useProjectSteps`), `GameMatchModel` (port of `useGameMatch`),
`CricketTurnModel` (`useCricketTurn`), `TrackerSettingsModel`
(`useTrackerSettings`), `ConnectionEditorModel` (`useConnectionEditor`),
`ConnectionFormModel` (`useConnectionForm`), `GoalFormModel`
(`useGoalForm`; it also drives `GoalPlanFields`, §10.6), `TrackerDraftModel` (`useTrackerDraft` +
`useCreateTracker`), `PreviewModel` (`useTrackerSettingsPreview`),
`RemoteTrackerViewModel` (`useRemoteRecord` + `useSpaceRecord`, the block
read and the copy state of §9, and `useRemoteEntries`), and at web
`ddecb23` `AreaViewModel` (`useArea`) and `NewAreaViewModel` (binding
TrackerKit's `NewAreaDraft`); the import sheet binds 09's
`WorkoutImportViewModel` (`useWorkoutImport`: an app-target file of 09's
over TrackerKit's `WorkoutImportState`, C-186). 00 §5 maps these to their canonical
`…ViewModel` names (`TrackersListViewModel`, `ChartSheetViewModel`,
`GoalFormViewModel`, `SettingsPreviewViewModel`, …).

Books and films (P10, D-31; web `7ad3c23`) add no file here: their screens
are 14's (`Tracker/Screens/Tracker/Library/`, 14 §3.1, the sheets' view
model `LibrarySheetViewModel` with them), and 12's files place them. The web
files of this slice that P10 touched are `create/NewTracker.jsx`,
`create/Steps.jsx`, `tracker/Tracker.jsx`, `tracker/TrackerBody.jsx`,
`tracker/TrackerFoot.jsx`, `tracker/TrackerSettings.jsx`,
`tracker/game/Scorecard.jsx`, `tracker/settings/DetailsFields.jsx`,
`tracker/settings/InputFields.jsx`, `trackers/TrackerListRow.jsx`,
`hooks/useCreateTracker.js` and `hooks/useOneTap.js`; the same change gave
the tracker page's foot, the settings Save bar, New tracker's foot and the
scorecard their scroll edges (10 §6.5; §7.2, §8.4, §10.3, §11.2).

### 1.2 Routes this slice adds to `AppRoute`

File 11 §1.2 defines `AppRoute`; this file uses and adds:

| Web path | `AppRoute` / `FlowRoute` | Notes |
|---|---|---|
| `/trackers`, `/trackers?group=checkin`, `/trackers?group=folder` | the Trackers tab root, `TrackersViewState(view: .list, group:)` | grouped by area unless the address says `?group=checkin` (web D-53, 00 C-320: `Grouping(address:)`); `?group=folder` is by area too and is what `AREAS_PATH` still writes; arriving from an area's `Open on Trackers` carries the area's folder URI as a one-shot hint (§2.8) |
| `/profile/:actor/app.ethogram.folder/:rkey` | `.area(uri:)` (11's `RecordRoute`) | your own area's page (§3.3); someone else's opens their profile; `openArea(folderOrUri, replace:)` (11) pushes it, and anything that isn't an area opens Trackers grouped by area |
| `/trackers/board`, `?board=<rkey>`, `?group=checkin` | the Trackers tab root with `view: .board`, `boardKey`, `group` (by area unless `?group=checkin`) | `/insights`, `/insights/*` redirect here; `/folder/*` to `/trackers` (`routes.jsx`) |
| `/profile/:actor/:nsid/:rkey` and `/space/:authority/:type/:skey/:did/:nsid/:rkey` | `.tracker(uri:, suffix: nil)` | a tracker's page, yours or someone else's (§7.1) |
| `…/history` | `.tracker(uri:, suffix: .history)` | the whole history |
| `…/log` | `.tracker(uri:, suffix: .log)` | the page with the log sheet opened once; the route then becomes the page's (replace) |
| `…/edit`, `…/edit/:section` | `.trackerSettings(uri:, section:)` | sections `details`, `input`, `goal`, `metrics`, `checkins`, `sharing`, `connection`, `more` |
| `/trackers/new`, `/trackers/new/details`, `/goal`, `/who`, `/all` | `FlowRoute.newTracker(step:)` | `step: .kind, .details, .goal, .who, .all`; `?kind=auto`, `?kind=books` and `?kind=films` start on that kind (§11.1) |

Movers (keep the web names): `openTrackers()`, `openBoard()`,
`openCreate()`, `openTracker(uri, suffix:)`, `openTrackerSettings(uri,
section:, addCheckpoint:)` (11 §1.2; `addCheckpoint: true` with `section:
.goal` is the page's `Add` and `Add a checkpoint`, §7.14, §10.1), and
(11's, P8.4 and P8.6) `openArea(_:replace:)` and the
overlay `OverlayCenter.openImportSheet(_:)` (not a route: the
`.import` overlay, which needs an account), and (P10) the overlay
`OverlayCenter.openLibrarySheet(_ trackerUri: String, uri: String? = nil,
film: FilmWork? = nil)` (11 §1.2, 00 §3.14; the `.library` overlay, which
needs an account, 14's sheet: Add a book or Log a film), which these
screens call with the tracker's URI alone (`uri` and `film` are passed
only by 14's own parts). A deep link builds the full stack:
`[.tracker(uri)]` under the Trackers tab for a settings link
(`[.tracker(uri), .trackerSettings(uri, section: nil)]`, and a section's on
top of that: `[.tracker, .trackerSettings(nil), .trackerSettings(section)]`),
so the system back button leads from a section to the whole settings, then the
page, then Trackers (the web's `useBack`: a section goes back to its settings).

A record link whose `:actor` is a handle reaches `TrackerRouteView` and
`TrackerSettingsView` with `uri == nil` until 11's port of
`useRecordUriState` says why: `RecordUriState { uri, status: .ready |
.resolving | .missing | .offline | .failed, retry }` (11 owns it with
`RecordRoute`; `.missing` means the lookup answered with no account, and
`retry()` asks again after `.failed`). §7.1 and §10.2 draw each status.

**The made toast rides to the new page.** New tracker (§11.7), Duplicate
(§10.10) and Track this too (§9.3) toast that the tracker was made, then
open it with the toast's id (the web's `madeState(toast)` in the
navigation's state). Natively the mover takes it as a one-shot hint,
`openTracker(uri, madeToast: id)` into 11's `RouteHints` keyed by the URI;
if that page then says the tracker wasn't saved (the store refused the
create, §1.5), it dismisses that toast. The web only honours a toast id from
the current page load (`LOADED_AT`); a hint is consumed once, which is the
native equivalent.

**Signed out (D-22).** Only `.tracker(uri:, suffix: nil)` and
`.tracker(uri:, suffix: .history)` are public pages (11's `publicPageOf` /
`AppRoute.isPublic`): both draw the read-only page of §9.4, the owner's own
tracker included. `…/log`, `…/edit[/:section]`, the Trackers list and board
(any `?board=`), a folder's link (an area's page), `/trackers/new` and the
`/space/…` form show the sign-in, which returns to the link. On iOS a signed-out tracker
page is reached only by a link the app receives (universal links, I-7), so
it is built after the signed-in screens.

### 1.3 The List | Board switch is state, not a push

On the web List and Board are two routes with a `nav` segmented control
whose focus is carried across the remount (`ViewSwitch.jsx`'s armed focus).
Natively they are one screen, `TrackersScreen`, whose content switches on
`TrackersViewState.view` with no navigation push, so:

- the switch keeps focus by itself (no armed-focus workaround);
- `group` and `query` are shared by both views, exactly as the web carries
  `?group=checkin` across the switch (`useTrackersView().search`);
- persist `view`, `group` and `boardKey` with `@SceneStorage` (keys
  `trackers.view`, `trackers.group`, `trackers.board`) so a relaunch returns
  to the same view (the web keeps them in the URL; this is the native
  equivalent of a reload); an account change puts them back to their
  defaults (§1.6);
- the query is **not** persisted (the web's is `useState`, reset on leaving).

A deep link to `/trackers/board?board=<rkey>` sets `view = .board`,
`boardKey = rkey`; `/trackers?group=checkin` sets `view = .list`,
`group = .checkin`, and a `/trackers` that names no grouping `group =
.folder`.

**By area first (web D-53, 2027-01-01; 00 C-320).** The web's list and board
are grouped by area unless the address says `?group=checkin`
(`utils/boardGroups.js#groupFrom`, `groupQuery`). Here:

- `TrackersViewState.Grouping.start` is `.folder`. A new scene, the shell
  starting over after an account change, a stored `trackers.group` that is
  neither word, `openList()` and `openBoard(key:)` with no grouping all
  begin there; a stored `"checkin"` stays by check-in, so a scene that was
  left by check-in comes back to it.
- `Grouping(address:)` reads an address's `group` as the web does: only
  `checkin` is by check-in, and no value, `folder` and anything else are by
  area. `Grouping.query` is what the web writes: nothing for by area,
  `group=checkin` for the other. `DeepLink` goes through it, and an address
  still goes over what the scene kept.
- The select lists `Grouping.choices`, area first, in the web's words
  (`label`: `Area`, `Check-in`; `phrase`: `Grouped by area`, `Grouped by
  check-in`).
- All of it is held to the web's by `Fixtures/trackers-grouping.json`
  (`TrackersViewStateTests`).

**The board first (web D-39, 2026-12-31; 00 C-307).** The web's Trackers tab
opens the board: `TRACKERS_PATH` is `/trackers/board`, and `/trackers` is
still the list (`LIST_PATH`). The two addresses mean what they meant, so the
links above hold. Here:

- `TrackersViewState()` starts on `.board`, and a stored `trackers.view`
  that is neither word reads as `.board`; a stored `"list"` stays the list.
  So a new scene and the shell starting over after an account change open
  the board, and a scene that was left on the list comes back to the list.
- `Paths.trackersPath` is `Paths.boardPath`; the list is `Paths.listPath`.
  `PageTransition.placePaths` is `["/", "/trackers/board", "/friends",
  "/profile"]`, and the list and the board are the two views of one screen
  (`trackersViews`), so the list is a place's own page too (`isPlacePage`)
  and the switch between them moves nothing. Vectors (`check-shell.mjs`'s,
  in `PageTransition.Kind`'s words): Home to the board, or to the list →
  `.tab`; the board to a tracker's page → `.forward`, and back → `.back`;
  the board to New tracker → `.present`, and its close → `.dismiss`; the
  list to the board and back → nil.
- The router: `openTrackers()` opens the board (what the web's
  `TRACKERS_PATH` links do: All trackers on Home, Your trackers, the page a
  deleted tracker leaves for, a record with no address), `openList()` the
  list, `openArchivedTrackers()` and `openAreas()` the list as they did.
  Search (Spotlight, the intent) opens the list, where the search field is.
  The legacy `/folder/*` redirects to the list, as the web's does.

### 1.4 Shared reading of the clock and the minute

- `useMinute()` → a `TimelineView(.everyMinute)` around anything that
  prints "now"-dependent words (row readings, tile models, the page head,
  history day words). The view model takes `now: Date` as an argument and
  never calls `Date()` inside TrackerKit (TrackerKit functions take `now`).
- `useTrackerClock()` → `ClockReader` (app target): `running`
  (`store.runningTimer`), `liveSeconds` and `liveFor(uri)`; ticks once a
  second only while a clock runs (`TimelineView(.periodic(from:, by: 1))`
  scoped to the views that show elapsed time, never the whole screen).
- `startClockWithToast(tracker, category:)` and `stopClockWithToast()` are
  `ClockActions` (app target) because they toast; the words come from
  TrackerKit:
  - stop: `Logged {1h 06m} of {name}` (success, 2.5 s); the name falls back
    to `the other tracker`.
  - start while another tracker's clock runs: `Logged {1h 06m} of {other}.
    {name} is running now.` (success, 3.5 s); `{name}` falls back to `This
    tracker`.
  - with no `category`, a start uses `lastCategoryFor(tracker)` (the last
    session's category if the tracker still has it).
  - `useArmedClock` (the legacy Record transport: running → last used on
    this device → the only time tracker) is **not used by any screen in
    this slice** today; port it as `ArmedClock` in TrackerKit
    (`armedClockTracker`, `readLastClock`/`writeLastClock` keyed by DID in
    `UserDefaults` key `tracker-last-clock`) because the App Intents "Start
    my timer" and the Control Center control need exactly that choice. Its
    stop toast is `Logged {1h 06m}` (info, 2.5 s).

### 1.5 The shared state cards (`screens/shared/LoadNotice.jsx`, `MissingRecord.jsx`)

Two pieces every screen in this file uses for a load that failed (spec §10
item 5, "An absence needs a whole load" and "Out of date"). A failed load is
never read as none or gone: the reason comes from 05's
`TrackerPage.missingState(_:online:)` (`.wait`, `.offline`, `.failed`,
`.gone`), over the store's `status`, `loadedAt` and `settledAt`.

**`LoadNotice`** (TrackerKit value, `Util/Trackers/LoadNotice.swift`, port of
the pure `loadNotice` the JSX exports): `LoadNotice.make(_ facts:
LoadFacts, total: Int, online: Bool, isOver: Bool = false, stale: String? = nil) -> LoadNotice?`
over 05's `LoadFacts` (the store's `status`, `loadedAt`, `settledAt`), with
`text`, `retry: Bool`, `offline: Bool`; `stale` defaults to `These may be
out of date. The server didn’t answer.`, and to `These may be out of date.`
alone when `isOver`: the account's session has ended, which the server did answer and
the sign-in toast says (the web's `ended`, `c8fe5884`).

- `total == 0` → nil (the screen's own empty or failed card says it).
- `status == .error` (the first load failed, but trackers were made since):
  online `Your other trackers didn’t load.` with Try again; offline `Your
  other trackers load once you’re back online.`, offline icon, no Try again.
- `status == .ready`, `settledAt` set, `loadedAt` nil, online (a refresh
  that failed over this device's copy): `stale`, with Try again.
- Anything else → nil.

Vectors (node over the function as it stands at HEAD): `(error, total 0)`
→ nil; `(error, total 2, online)` → `Your other trackers didn’t load.`,
retry; `(error, total 2, offline)` → `Your other trackers load once you’re
back online.`, no retry, offline; `(ready, settledAt 5, loadedAt nil, total
3, online)` → the default `stale`, retry; the same offline → nil;
`(ready, loadedAt 1)` → nil; `(ready, settledAt nil)` → nil; `(loading)` →
nil; `stale: "These figures may be out of date."` with `total 1` → that
text, retry.

**`LoadNoticeView(notice:)`**: an ink line with the alert icon (18 pt; the
offline icon when `offline`), the text announced as a status when it
arrives (`AccessibilityNotification.Announcement`, polite), and, when
`retry`, a text-variant small `TryAgainButton` after the words (in the
text's column when it wraps). With no notice it takes no room and says
nothing; keep it mounted so a notice that arrives is announced.

**`MissingRecordView(why:, title:, action:, onRetry:, busy:, live:)`**:
`why` is `.failed`, `.offline`, `.gone` or `.refused`; an `EmptyState`
with:

- icon: the alert for `.failed` and `.refused` (errors are ink with the
  icon, never red), the offline icon for `.offline`, none for `.gone`;
- message: the caller's, or for `.failed` with none `FAILED_LINE` = `The
  server didn’t answer. Check the connection and try again.`;
- actions: `.failed` puts a small `TryAgainButton` first, then the caller's
  `action` (a way on); the others show only the caller's `action`;
- announced (`live`) by default for every `why` but `.gone`, which is
  announced only when the caller says so (it replaced a loading state).

**`TryAgainButton(size:, variant: .secondary, onRetry:, busy:)`**: label
`Try again`, busy label `Loading again`. Without `onRetry` it runs
`await store.refresh()` and is busy until it answers **and** while the
store's own retry runs (`store.retrying`: Try again pressed elsewhere, a
reconnect or foreground resync), so the card keeps its button and the button
keeps focus; with `onRetry` it is busy while `busy`. A press while busy does
nothing. When the retry's answer replaces the card while the button held
VoiceOver focus, focus moves to the screen's title (the h1), never to
nothing.

**`.refusedCard(uri:active:)`** (port of `useRefusedCard`): while a "wasn't
saved" card is up, call 02's `store.claimRefused(uri)` (`String?` in,
`Bool` out; the store has no counterpart of the web's `useClaimRefused`)
from `.onChange(of: store.refused, initial: true)` while `active`, so each
new refusal of that tracker is claimed again and the store's dropped-write
toast leaves it out; and dismiss the made toast the route hint carries
(§1.2) when `ToastCenter.isShowing(id)`.

**The failed-first-load toast.** A screen that draws its own card for a
failed first load registers with 11's `LoadErrorCenter` while the card is up
(`register()` on show, `unregister()` when it goes or the screen leaves;
counted), so the app-wide toast stands aside and the card announces itself
instead. This file's screens register while: the list or the board has
`store.status == .error` (§2.7, §4.5); a tracker's page or its settings show
a card for one of yours that isn't here with `status == .error` (§7.1,
§10.2).

### 1.6 An account change (P9.1, D-29; web `2ac5180`)

The web reloads into the other account (`useAuth.switchAccount`'s
`window.location.replace(to)`, to `/` or the link the sign-in page's
switch carries, from Welcome back or Is this you?; a sign-out that
carries on as `next` reloads to `/`), so nothing here outlives it. iOS
rebinds the same stores to the next account in process (03 §2.2a; 02's
C-127, no reload and no rebuilt view tree, 23 §6.1), and 11 §2.1
starts the shell over: every overlay closes (the import sheet with its
bytes and previews, §7.13), the flow cover goes (New tracker and its
draft), every tab's path empties (a tracker's page and its settings, an
area's page, someone else's tracker), `RouteHints` (the made toast's
hint, §1.2) and the toasts (a chart's or an area's `Undo`) are cleared,
and the app lands on Home (or the link the sign-in's switch carries).
What this slice holds itself starts over with it:

- every view model here reads the container's `TrackerStore` (and
  `SpaceStore`), which the rebind points at the next DID in place, so
  none is handed a new store; the pushed screens' view models go with the
  emptied paths. The Trackers tab's root is not a path and is not rebuilt
  (no `.id(did)` on the root, 23 §6.1), so its `TrackersListModel`,
  `BoardModel` and `DashboardModel` stay, read the rebound store, and
  drop what they hold for the account left as the next two items say;
- `TrackersViewState` (§1.3) starts over with the shell, at its row of
  02's account-change hub (02 §3.10, C-129, row 2: `leaving` with
  `.switched` or `.signedOut`), never by watching the DID
  (`view: .board`, C-307; `group: .folder`, C-320; `query` empty,
  `boardKey` nil, `weekOffset` 0, no `selection`), and its three
  `@SceneStorage` values with it:
  `@SceneStorage` belongs to the scene, not the account, while the web's
  reload lands with no `?board=` or `?group=`, and `boardKey` and the
  inspector's `selection` name the last account's records. A link the
  switch carries (`to:`) sets them as any deep link does (§1.3);
- `BoardUndo` lets go of the toast id it holds (the same row);
- `ArmedClock`'s last clock (`tracker-last-clock`, §1.4) stays, keyed by
  DID, as on the web (signing out of an account doesn't clear it there
  either), so switching back finds it;
- a tracker's settings left with unsaved changes in another tab: §10.11
  and I-79.

---

## 2. Trackers, the list (D4; `Trackers.jsx`, `TrackerListRow.jsx`, `TrackersTop.jsx`, `ViewSwitch.jsx`, `useTrackersView.js`)

### 2.1 Entry and purpose

The Trackers tab root (`/trackers`). The direct way to use the app (D-15):
every tracker grouped by the check-in that asks for it, each row with its
reading and its one-tap action; the row opens the tracker's page. Search
matches names and descriptions; archived trackers wait folded at the foot.
Grouped by area (D-13, D-27: a folder is an area in the UI), it is where
areas are made (`New area`), and each area's heading opens the area's page,
where it is changed (§3).
Reached from the tab bar / sidebar "Trackers", `openTrackers()`, and the
inspector's and page's back.

### 2.2 Layout, phone (D4)

Top to bottom, 16 pt gutters:

1. **Header** (`TrackersHeader`, phone): title `Trackers` (34/40, the
   screen's one `h1`) with, on the right, a 44 pt round search `IconButton`
   named `Search trackers` (toggles the search field; `aria-expanded` →
   `.accessibilityValue("Expanded"/"Collapsed")`; closing it also clears the
   query) and an ink pill button `+ New` (`primary`, `sm`, `pill`, plus icon)
   that opens New tracker (`openCreate()`, the flow cover).
2. **Search field** (only once opened), full width, label and placeholder
   `Search trackers`, a clear button, and focus moves into it when it opens.
   Esc (hardware keyboard) on an empty field closes it.
3. **List | Board** segmented across the width (`Segmented(kind: .nav)`,
   label `View`, items `List`, `Board`; the current one `.isSelected`).
   Under it, the **load line** (`LoadNoticeView`, §1.5) over the list it
   didn't stop, its icon in line with the rows' text (20 pt above, 16
   below): `LoadNotice.make(store's LoadFacts, total: live + archived,
   online:, isOver:)` with the default `stale` words; `isOver` is the client's
   `needsSignIn`, here and on the board alone. Not drawn while a §2.7 state
   replaces the list.
4. **Tools row**: left, the count (13/18 at 600 `dim`, an announced status):
   `{n} tracker` / `{n} trackers`, or while searching `{n} match` /
   `{n} matches` (the count of matching trackers plus matching archived
   ones). Right: the group select, `SelectMenu(look: .bare, size: .sm,
   label: "Group trackers")` with options `Grouped by area` and
   `Grouped by check-in`, in that order (`Grouping.choices`; the area
   value stays `folder`, and the list opens by area: D-53, C-320).
5. **Groups** (10 pt apart):
   - **A finished check-in folds** into one `ConceptDisclosure` at the top
     (D4 "✓ Morning check-in · Done 07:12 · 2"): icon a check (stroke 2.8),
     title `{Name} check-in`, meta `Done {HH:MM} · {n}` (or `Done · {n}`
     with no finish time); expanding shows its rows. Nothing folds while
     searching (every match shows).
   - **Every other group** is a section: heading (display 18 at 800,
     `.isHeader`) with its meta beside it (13/18 at 600 `dim`), then the
     rows. Titles and metas from `checkinGroups` (§2.4): `Evening check-in`
     `20:30 · 6 to go`; `Not in a check-in` (no meta).
   - With **no check-ins at all**, or none that asks a live tracker, one
     group with no heading (accessibility label `Your trackers`):
     `Not in a check-in` heads the rest only under a check-in's group
     (C-323, web spec §10.68).
   - Grouped by **area** (no artboard: spec §6 "Areas", "Grouped by
     area"): each area's heading is its name (`Area` for a nameless one,
     08's `AREA_WORDS.one`) **as a link to the area's
     page** (`openArea(folder.uri)`, §3.3), with meta `{n} tracker(s)`
     beside it; there is no `⋯` on a heading any more (the area's page
     holds Edit, Edit details and Delete). An area with no live tracker
     keeps its place with meta `{n} challenge(s)` when it holds challenges
     (else no meta) and one line under the heading, first match:
     `Its trackers are archived.`; `{n} private tracker(s) isn’t / aren’t
     available here.` or `… hasn’t / haven’t loaded yet.` when its only
     trackers are personal-space ones this device can't draw (08's
     `areaPrivateWords`); `No trackers in it yet.` when it holds only
     challenges; else `Nothing in it yet.`. Trackers no area holds come
     last under `In no area` (no heading at all when there are no areas);
     a tracker in two areas shows in both. An area holding personal-space
     trackers draws them in the order its private part keeps (§2.4).
   - Grouped by area on a phone, a text button `+ New area` sits at the
     list's end (not while searching); it opens the New area sheet (§3.2).
6. **Archived** (only when there are archived trackers matching the query):
   a `ConceptDisclosure` titled `Archived`, meta `{n} tracker(s)`, 24 pt
   above; open by default while searching, when every tracker is archived
   (§2.7), or when arriving from the board's `See it in the list` / `See
   them in the list` (`openArchived`). Rows are the archived trackers,
   most recently archived first, each reading `Archived {12 Oct}` and with
   no action.

Content scrolls under the large title; pull to refresh runs
`store.refresh()` (NET; a native addition, data-map §6.5 lists it).

### 2.3 Layout, iPad (DD3's header, list body)

- Header row: title `Trackers` (42/48) on the left; on the right a search
  field (`SearchField(size: .sm)`, label and placeholder `Search trackers`,
  a `KbdHint("/")` when hardware-keyboard shortcuts are on, width clamp 180
  to 320) and the `List | Board` segmented sized to its words. **No** `New`
  button here: New tracker is the sidebar's (`N`).
- The list column keeps a 760 pt measure; the groups sit on one `surface`
  card (radius 24 = `--r-card`, padding 12/20/12, a 1 pt `fill2` ring).
- Tools row: the count at the left; at the right, grouped by area, a text
  button `+ New area` first, then `SelectMenu(look: .outline, label:
  "Group by", lead: "Group by")` with options `Area` and `Check-in`, in
  that order (D-53).
- `/` focuses the search field (hardware keyboard; file 11 §2.12): on a
  phone it opens the field first.

### 2.4 Grouping (`useTrackerGroups` → TrackerKit `BoardGroups`)

`TrackersListModel.groups(by:, withEmpty: true)` re-derives when trackers,
entries, folders, the check-ins record, this device's check-in settings or
the minute change. Pure (port `utils/boardGroups.js` exactly):

- `checkinGroups(trackers, checkins, records, entriesByTracker, now,
  device:, later:)` → `[TrackerGroup(key, kind: .checkin|.none, checkinId,
  title, state: .active|.done|.paused|.none, meta, doneAt, toGo, trackers)]`.
  Live trackers only (not archived). Order: active (the one due soonest
  first, by `next.rank` then time), then done, then paused, then `Not in a
  check-in`. A tracker asked by several check-ins appears once, under the
  first group that claims it. Words:
  - title `{name} check-in` (name falls back to `Your`);
  - paused: meta `Paused`;
  - done: meta `Done {HH:MM} · {n}` (finished time of today's last finished
    occurrence; `Done · {n}` without one);
  - active: `{when} · {n} to go` or `{when} · Nothing left to ask`, where
    `when` is `20:30` today, `Tomorrow 07:00`, `{Weekday} 07:00`, else the
    schedule words: `Any time`; `Once a day` / `Twice a day` / `{n} times a
    day`; `{Once|Twice|n times} a week`; `{…} a day, at random`.
- `folderGroups(trackers, folders, withEmpty:, parts:, privateRead:,
  partsLoading:)` as described in §2.2 step 5 (group-space descriptor
  folders, i.e. folders in a space, are never shown). The model passes
  `parts: store.folderParts`, `privateRead` = the personal space was read
  whole this session, and `partsLoading` = it can be read here but hasn't
  been yet (`useAreaPartsState()`: `reachable && !privateRead`, 02). With
  no parts it groups by the public folders alone, as before; with parts,
  each area that has one groups by 08's `areaMembers` joined order (the
  part's order, a public member only while the folder still lists it),
  and the personal-space trackers it can't draw are set aside, so the
  area is never called empty or archived for them (their line is
  `areaPrivateWords(n, partsLoading ? .loading : .unavailable)`, 08's
  `PartsHold`, C-174).
  Vectors (node, the snapshot of fixture `--variant areas` at 18 Oct 2026
  20:20, without the space fixture's trackers; scratch `v5.mjs`): Body's
  part lists 8 members; with `privateRead` true Body groups `Run`,
  `Strength`, `Stretch`, `Water`, `Meditate`, `Weight`, `Mood` (`7
  trackers`) and nothing is set aside (a personal-space tracker not loaded
  after a whole read is gone); with `privateRead` false the same 7 and 1
  set aside (Resting pulse), whose line, were it the area's only tracker,
  would be `1 private tracker isn’t available here.`; Home groups `Garden
  log`, `Kitchen reno`, `Reading` (`3 trackers`).
- `filterGroups(groups, query)`: a tracker matches when its name plus
  description contains **every** word of the query (case-insensitive);
  empty groups drop. `countTrackers` counts each tracker once.
- `archivedTracks(trackers)` (most recently archived first) filtered by
  `matchesQuery`.

### 2.5 A row (`TrackerListRow` → `TrackerRow`)

`TrackerRow(color: TrackerLabels.colorIdOf(tracker) (= labelOf(tracker) ??
.grey), icon: TrackerGlyph, name: name ?? "Untitled", subtitle: rowReading(…),
target: .open(tracker), action:)` (the colour a `TrackerLabel`, as built:
K1.4's `Util/Labels.swift`, its `TrackerRef?` overload added at K1.2).
Note the two name fallbacks: the row
(and its `sheet` labels) say `Untitled`, while `oneTapFor`'s own
accessibility labels (`toggle`, `step`, `start`, `stop`, `open`) fall back
to `this tracker`.

**The reading** (`boardTiles.rowReading`, TrackerKit `RowReading`, 05
§2.13.2): a figure with its unit and scope, then ` · {pace}` for a goal
with a date or checkpoints (below), then ` · automatic` when connected
and not a library (Books and Films never read `automatic`, below), then
` · off your profile` or ` · private space`; an archived tracker reads
only `Archived {short date}`. The figure by kind:

| Tracker | Reading |
|---|---|
| project | `{done} of {total} steps`, or `No steps yet` |
| time, running here | `Running · {1h 06m}` (ticks) |
| time | `{1h 06m} today`, else `{1h 06m} this week`, else `Nothing this week` |
| list | `Last {note|entry|pick} {today|yesterday|Thursday|12 Oct}`, else `No notes yet` / `No entries yet` / `Nothing picked yet` |
| dataset | `{n} of {t} session(s) this week` (weekly streak goal), else `{n} session(s) this week` |
| dataset · workout (P8.5; `workoutRowWords`, 05) | in its sport's words: `{n} of {t} {runs} this week` (weekly streak goal); `{x} of {target} this week` (a weekly distance reach); `No {runs} yet` (never logged); `{27.5 km} this week` (the distance column on); else `{n} {runs} this week`; `''` (no reading) while a private distance waits for the private parts |
| game | `{n} played this week` + ` · {w} won` when any |
| number · counter | `{n} of {target} {unit}` (a pace target), else `{n} {unit} today` |
| number · toggle | `{n}-day streak` / `{n}-week streak` (streak goal, n > 0), else `Done today`, else `{k} of {d} days this week`, else `Not done yet` |
| number · rating | `Not rated yet`, else `{word} · {n} today` (word from the rating labels) or `{n} today` |
| number · amount, reach goal | `{x} of {target} {unit} today` (latest, per day); `Nothing logged yet` (latest, nothing logged); else `{x} of {target} {unit}` (the engine's `current`) + ` on average` (+ ` {scope}`) for a mean, or ` {scope}` for a sum with a period, where `{scope}` is `scopeWords(goalScopeOf(goal))`: `today` / `this week` / `this month` (no tail for an all-time sum or a latest that is not per day) |
| number · Books or Films, no goal (P10, D-31; 14's `Library.libraryRowWords`, 14 §2.7) | this year's count in the library's words: `{5} books this year` / `{1} book this year` (`films` / `film`); `None finished this year` / `None watched this year` when every entry is from an earlier year; `Nothing finished yet` / `Nothing watched yet` when there is none. With a goal, the amount's reach row above, as any number tracker |
| number · counts another app's records | `{n} {post|posts} today` (unit singular for one) |
| number · amount, otherwise | `{71.4 kg} today` / `yesterday` / `{x} on {Thursday}`, else `Nothing logged yet` |

**The pace on a row** (P9.2, D-30; no artboard, spec §6 "Pace toward a
goal" and §7 "Pace words"): a goal that builds over time and has a date or
checkpoints adds its pace in a few words after the figure, `paceClause(
tracker, entries, now:, partsState: ctx.partsState, line: figure)` (05
§2.5.14, over 04's `GoalPace.paceShort`, 04 §2.21): `on pace`, `{3 books}
behind the pace` (a count in whole numbers, a time as a duration, a
measured figure in the viewer's units), or past its date `past {Dec 31}`
when the figure already prints `of {target}` and `{1 books} to go, past
{Dec 31}` when it doesn't (a toggle's `Not done yet`, a counter's day);
nothing when the goal is met, before the plan's first day, with no plan,
while entries are not loaded, or while a goal on a private column waits
for the parts (04's `ProjectModel.goalPartsHold`, §3.8). The clause comes before
` · automatic` and who can see it. A total or a count that counts from its
start (`goal.countFrom == "start"`) reads its figure since that day (04's
`GoalEngine.countFromDay`), so `4 of 12 films` counts only the films since
it. Vectors (node 22, en-US, metric; check-trackers.mjs group "pace on
the rows and the tiles, and a total counting from its start (D-30)",
lines 1583 to 1721, now 17 Dec 2026 12:00 UTC; the bench pins `TZ=UTC`
itself, and this group gives the same words with `TZ=Europe/London`
forced; scratch `12a/rows-bench.mjs`): Books `23 of 24 books · on
pace`; behind `19 of 24 books · 3 books behind the pace`; on 5 Jan 2027 `23 of 24 books · past Dec
31, 2026`; met `25 of 24 books`; no plan `23 of 24 books`; off your profile
`23 of 24 books · on pace · off your profile`; a weight coming down `78.0
of 75 kg · 1.9 kg behind the pace`; a toggle past its date `Not done yet ·
72 days to go, past Dec 10`; a counter `37 push-ups today · 2,463
push-ups to go, past Dec 10`; a journal `Last note yesterday · on pace`
and `Last note Dec 8 · 1 note behind the pace`; a time tracker `Nothing
this week · 11h 53m behind the pace`; a form whose goal reads a private
column, parts not read `0 sessions this week`, read `0 sessions this week
· 476 reps behind the pace`; Films counting from 1 Nov `4 of 12 films · 2
films behind the pace`, with no date `4 of 12 films`. 04's words
themselves, check-goal-pace.mjs group "the pace in a few words:
paceShort, paceClause, paceReading" (line 602, now 17 Dec 2026): 15 of 24
books against the line's 22 `7 books behind the pace`; on 5 Jan 2027 `1
books to go, past Dec 31, 2026`, after a figure carrying `of 24` `past Dec
31, 2026`; a weight coming down `1.2 kg to lose, past Dec 31, 2026`;
behind by less than prints `on pace`; met, no plan, the plan's first day
or entries not loaded say nothing; a journal counting from 1 Nov `3 of 10
notes` and `4 notes behind the pace`. The preview's
`--variant pace` (`ARTBOARD_NOW`, 18 Oct 2026 20:20; scratch
`12a/pace-fixture.mjs`): Books `15 of 24 books · on pace`, Sketchbook
`Last note today · 4 notes behind the pace · off your profile`, Films `9
of 12 films · past Oct 8`. (`1 books` is the tracker's own free-text unit,
04's matter, as the head's `1 books to go` is.)

**Books and Films** (P10, D-31; no artboard, spec §6 "Books and films"). A
tracker is a library only by its connection (14's `Library.libraryOf`),
and its row reads the year, never `today`, never `automatic`; who can see
it still follows. Vectors (node 22; check-library.mjs group "the row, the
tile and the one tap read as the head does: this year, by hand", line 360,
which pins `TZ=America/Los_Angeles`, now Thu 17 Dec 2026 18:30; 119/119
pass): entries on 2 Nov 2025, 7 Oct 2026 and 3 Dec 2026 → `2 books this
year`; one in March → `1 book this year`; Films with only one from 2025 →
`None watched this year`; none → `Nothing finished yet`; off your profile
→ `2 books this year · off your profile`; a yearly reach of 24 → the
goal's reading, not `2 books this year`; a plain Bluesky connection still
ends `automatic`. The preview's `--variant library` (`ARTBOARD_NOW`, Sun 18
Oct 2026 20:20 BST, `TZ=Europe/London`, en-US; scratch
`12b/lib-fixture.mjs`): Books `5 books this year` (off your profile `5
books this year · off your profile`, archived on 10 Oct `Archived Oct
10`), Films `9 films this year`.

**The action** (`useOneTap` → TrackerKit `OneTap.action(for: tracker,
entries:, running:, now:, cal:)`, 05 §2.17's port of `oneTapFor(tracker,
entries, running)`, with the row's minute `now`, §1.4, and no default,
C-31; bound by `OneTapModel`): none for an archived
tracker, or a connected (auto-tracked) number tracker that is not a
library. Otherwise:

| `action` | Button | Accessibility label | Does |
|---|---|---|---|
| `toggle` | check icon, `kind: .toggle`, `pressed` = done today | `{name} done today`, the same whether done or not: the toggle's `.isSelected` says done (VoiceOver: "Stretch done today, toggle button, selected") | `store.tapToggle(t, entries)` (haptic `.success` on done, `.impact(.light)` on undo) |
| `step` | plus icon | `Add {step} to {name}` | `store.stepCounter(t, stepScaled)` (the only tap path; never reimplement with `logNumber`) |
| `start` | `▸ Start` (wide, play icon 12) | `Start the clock on {name}` | `ClockActions.start(t)` (stops and logs any other clock first, §1.4) |
| `stop` | `■ Stop` (wide, `kind: .solid`) | `Stop the clock on {name}` | `ClockActions.stop()` |
| `open` | `Open` | none: it opens the row's own page, so it is a second way in for a pointer only (`.accessibilityHidden(true)`, out of the keyboard order); the row is one stop (`oneTapFor` still names it `Open {name}`) | `openTracker(uri)` (games and projects) |
| `sheet` | `Pick` (choice list), `Note` (other lists), `Rate` (rating), else `Log` | `Pick one for {name}` / `Add a note to {name}` / `Rate {name}` / `Log {name}` | `OverlayCenter.openLogSheet(trackerUri:)` |
| `library` (P10, D-31) | `Add` (Books) or `Log` (Films), the words alone, no icon | `Add a book to {name}` / `Log a film in {name}` | `OverlayCenter.openLibrarySheet(uri)` (14's sheet, 14 §7, §8) |

The `library` action comes before the connected check, so a Books or Films
tracker keeps its one tap while every other connected tracker has none.
Vectors (check-library.mjs line 360, as above): Books → `{ action:
"library", label: "Add", ariaLabel: "Add a book to Books" }`; Films with
no entries → `{ action: "library", label: "Log", ariaLabel: "Log a film in
Films" }`; archived → none; a plain Bluesky connection → none. The fixture
(`12b/lib-fixture.mjs`) gives the same two, `done: false`, `pressed` and
`step` nil.

Every measured figure in a reading (a number amount or a form column with
a `dimension`, P8.1) prints in the viewer's system through 07's
`figures.js` (`measuredFigure`), never the stored base unit; computation
stays on the stored numbers. Workout readings (node, fixture `--variant
workouts` at 18 Oct 2026 20:20, `setUnitsViewer(system: "metric")`;
scratch `v1.mjs`, `v6.mjs`): Running `27.5 km this week`, Cycling `83.6 km
this week`, Pool swims `2,200 m this week`; imperial Running `17.09 mi
this week`, Pool swims `2,406 yd this week`; with a 40 km weekly reach
`27.5 of 40 km this week`; with a weekly streak of 6 `4 of 6 runs this
week`; with the distance column off `4 runs this week`; no entries `No
runs yet`; none this week `0 km this week`.

**Metric lines under a row** (P8.2, D-26 B; `TrackerListRow.jsx`,
`boardTiles.metricLines`, 05): a tracker with `metrics[]` passes
`details = metricLines(tracker, entries, now:, running:, liveSeconds:,
wait:)` (10's `TrackerRowDetails?`, handed on unchanged; C-193) to
10's `TrackerRow(details:)`: at most 3 read-only lines under
the reading, each `{label} {text}` then ` · {target}` when it has one
(`Longest day 10.0 km · at least 10 km`), and a last line `and {n} more`
when more are folded. A
line that repeats the row's own figure is left out (`figureSpec` `row`:
one fact, one place), a broken metric is left out, and none for an
archived tracker, a workout never logged, or entries not loaded. While
this device hasn't read the owner's private parts
(`usePrivatePartsHold(tracker, entries)` is `loading` or `unavailable`,
08), a line reading a private column is **left out**, never shown as
none (`wait: { metricReadsPrivate(tracker, $0) }`). Vectors (node,
`--variant metrics`, metric): Run `This month 47.6 km`, `Longest day
10.0 km` + `at least 10 km`; Ride `This week’s distance 57.50 km` + `at
least 60 km`, `Longest ride 44.30 km`, `Speed 22.5 km/h` + `at least 25
km/h`, then `and 1 more`; Running (`--variant workouts`) `Pace this month
5:30 /km`, `Longest run 21.1 km`, `Runs this week 4`; Ride under
`--variant private-fields` with the parts not read: 3 lines and `and 2
more` (the heart-rate line left out; scratch `v4.mjs`). The lines are a
static list outside the row's link and its action (10's
`TrackerRow(details:)`): no new control, and a tap on them opens the page
as a tap on the name does (the web's `openFromLines`). Natively they join
the row's open element, read after the reading (`"{name}, {reading},
{line}, {line}"`, each line `{label} {text}, {target}`, then `and {n}
more`; C-190), so the row stays two elements (§2.8).

Vectors (node, the fixture's Stretch): not done → `{ label: "Done",
ariaLabel: "Stretch done today", pressed: false }`; done today →
`{ label: "Done", ariaLabel: "Stretch done today", pressed: true }`; a
nameless toggle → `this tracker done today`. The row's name and its reading
each take up to two lines before an ellipsis (10's `TrackerRow`), so a
320 pt phone still shows the reading.

Native idioms (additions; file 10 §9.9 TrackerRow): in the `List`,
`.swipeActions(edge: .trailing)` repeating the one-tap action (same label
and icon) and, for number trackers whose action is a toggle or step, a
second action `Log` that opens the log sheet for an exact value;
`.contextMenu` with `Open {name}`, `Log`, `Edit` (settings) and, on iOS 27,
a `.contextMenu(menuItems:preview:)` preview of the board tile. The row's
label is `"{name}, {reading}"`; the action is a separate element.

### 2.6 Interactions summary

| Interaction | Call |
|---|---|
| Tap a row | `openTracker(uri)` (push `.tracker(uri:)` on the Trackers stack) |
| One-tap action | §2.5 |
| `+ New` (phone) / sidebar New tracker (`N`) | `openCreate()` |
| Search | `TrackersViewState.query`; clear with the field's clear button |
| Group select | `TrackersViewState.group` (shared with Board) |
| List / Board | `TrackersViewState.view` |
| Area heading (grouped by area) | `openArea(folder.uri)` (push the area's page, §3.3) |
| `+ New area` | the New area sheet (§3.2) |
| Pull to refresh | `await store.refresh()` |

### 2.7 States (`ListState`)

Shown instead of the tools and groups (`total` counts live plus archived),
first match wins (`ListState(status:, total:, query:, online:, phone:)`):

- **First load failed with nothing on this device** (`status == .error`
  and `total == 0`, so nothing made since either): `EmptyState(title: "Your
  trackers didn’t load", live)`; online: the alert icon, message `Check the
  connection and try again.` and a `TryAgainButton` (secondary; busy
  `Loading again` until the load answers and through `store.retrying`,
  §1.5); offline: the offline icon, message `They load when you’re back
  online.` and no button. While `status == .error` the screen registers
  with `LoadErrorCenter` (§1.5), so the app's toast stands aside.
- **Loading with nothing yet** (`status != .ready` and no trackers): a
  `Loading` container labelled `Loading your trackers` with four
  `SkeletonRow`s.
- **No trackers yet**: title `No trackers yet`, message `Make one from
  scratch, or start from a few ideas.`; on iPad two buttons, `+ New tracker`
  (primary, `openCreate()`) and `Show me ideas` (secondary, replays first
  run: `OnboardingState.show()`, file 11 §9); on a phone only `Show me
  ideas` (the header's `+ New` is the way to make one: one ink button a
  screen, spec §2.1).
- **Nothing matches the search** (query set, no live match and no archived
  match): title `No trackers match` (announced), message `Nothing called
  “{query}” in a name or description.`, button `Clear search`.

When none of those applies:

- **Every tracker archived** (not searching, no live tracker, at least one
  archived): no tools row; `EmptyState(title: "Your tracker is archived"`
  (one) / `"Every tracker is archived"`, message `Unarchive one to log it
  again, or make a new one.`), then, grouped by area, every area as its
  section (heading link, meta and its line, e.g. `Its trackers are
  archived.`: an area may hold challenges, and its page is still the way
  in), then the `Archived` disclosure, open (§2.2 item 6).
- **The load line** (§2.2 item 3): `Your other trackers didn’t load.` with
  Try again after a failed first load when trackers were made since
  (offline `Your other trackers load once you’re back online.`), or
  `These may be out of date. The server didn’t answer.` with Try again after
  a refresh that failed, or `These may be out of date.` alone with Try again
  where the account's session has ended; the list draws as normal under it.

Offline with data: the list works as normal (every one-tap is OFF); the sync
status (file 11 §2.6) says so in the header area.

### 2.8 Accessibility

- One `h1` (`Trackers`); group titles are `.isHeader` (h2); the count is
  announced when it changes during a search (debounced 500 ms, polite).
- A folded check-in is a header button with value Expanded/Collapsed.
- An area's heading is one element, `.isHeader` **and** `.isLink` (its
  words, the area's name), opening the area's page; its hit area is the
  row's height (the web's 44 px `--target` overlay on the words), the
  underline shown on hover only (spec §10.29 leaves a resting underline
  open: keep the web's look). The meta beside it is read after it.
- **Arriving from an area's `Open on Trackers`** (§3.6): the navigation
  carries the area's folder URI (the web's `state.area`); grouped by area,
  once the groups are drawn (or a load has settled without that area),
  scroll its heading to the middle (`ScrollViewReader.scrollTo(_, anchor:
  .center)`, animated unless Reduce Motion) and move VoiceOver and
  keyboard focus to the heading link (`@AccessibilityFocusState`,
  `@FocusState`), then clear the hint so Back or a relaunch doesn't repeat
  it (the web replaces the history entry without the state).
- Rows: two elements each (§2.5), one for a game or project (its `Open`
  is hidden). A toggle action is `.isToggle` with `.isSelected` when done
  and keeps one label. Haptics only where the store calls them
  (`tapToggle`, `stepCounter`).
- The load line and the state cards are announced when they arrive (§1.5).
- The search field is reachable as the first control after the title; with
  a hardware keyboard `/` focuses it (switchable off with the keyboard
  shortcuts setting, file 11 §2.12).

---

## 3. Areas: on the list, New area, and an area's page (D-13, D-27, P8.4; `FolderTools.jsx`, `NewArea.jsx`, `screens/area/*`, `hooks/useArea.js`, `utils/boardGroups.js`, 08's `areas.js`)

An area is a public folder in your repo (`app.ethogram.folder`; the UI
says Area and Areas wherever it said folder, the record, the collection,
the code names and `?group=folder` keep "folder"). Grouped by area, the
list makes them (`+ New area`) and each heading opens the area's page,
where its trackers, their order, its name, its description and Delete are
changed. There is no `⋯` on a heading and no folder sheet any more (the
web removed `FolderSheet` and `FolderMenu` with `FolderTools.jsx`'s −248
lines). An area holding trackers from the personal space keeps its whole
order in a private part there (`…folderPart`, 08's `areas.js`, 02's
`setAreaMembers`), so every members write goes through the store's one
chokepoint, `store.setAreaMembers(folder, order)`, which splits the order
(the leak rule); this file never writes `members` itself. A group's
descriptor folder is never an area: never listed, opened or offered. All
writes are OFF (the outbox); none toasts success except Remove and Delete,
which carry Undo.

None of this has an artboard: it is specified from the JSX and spec.md §6
"Areas" (built from the primitives the Trackers list and a tracker's page
use); spec §10.29 leaves the area heading's resting underline open.

### 3.1 On the list

§2.2 item 5, §2.4 and §2.8 have the groups, their words, the heading link
and the arrival from `Open on Trackers`. `+ New area`
(`FolderTools.jsx#NewFolderButton`: `Button(variant: .text, size: .sm,
icon: .plus) "New area"`, `AREA_WORDS.newArea`) sits in the tools row on
iPad (before the group select) and at the list's end on a phone (not while
searching); it opens the New area sheet.

### 3.2 New area (`NewArea.jsx#NewAreaSheet`)

A `ResponsiveSheet` (`SheetScaffold`: a sheet on a phone, a centred form
on iPad) titled `New area`, in two steps; each opening starts afresh at
step one with `Start empty` chosen. It opens with VoiceOver on its title.

**Step 1, Start from.** `ChoiceGroup(legend: "Start from")` of
`ChoiceCard`s, a single choice: `Start empty` (centred, no description),
then one card per area template (08's `constants/areaTemplates.js`,
`AREA_TEMPLATES`, in order: title the template's name, description its
blurb, aligned to the start): `Training` `Workouts, runs and recovery`,
`Writing` `Daily words and drafts`, `Art` `Practice and finished work`,
`Engineering` `Shipping and deep work`, `Family` `Bedtime stories, dinners
and outings`, `Study` `Sessions, books and a term paper`, `Garden` `Beds,
seedlings and harvest`, `Farm` `Land, animals and seasons`, `Kitchen`
`Home cooking and putting food up`, `Music` `Practice and recording`,
`Reading` `Books, pages and progress`, `Film and TV` `Watch logs, ratings
and a yearly goal`, `Listening` `Songs, new artists and albums`, `Tasting`
`Wine and coffee notes`, `Games` `Play, scores and backlog`, `Running`
`Distance, recovery and race day`, `Cycling` `Rides, recovery and bike
upkeep` (node, `AREA_TEMPLATES` at HEAD; scratch `v2.mjs`). A choice only
chooses (by tap, or the arrow keys with a hardware keyboard); `Next`
(primary, full; Return submits) goes on, as New tracker's What kind does.
Foot: `Cancel` (secondary) and `Next`.

**Step 2, the area.**

1. `ConceptField(label: "Name", maxLength: 100)`, prefilled with the
   template's name (empty for Start empty); placeholder `Body` only while
   you have no area yet; no autocomplete. The web marks it
   `data-tap-focus` (Next's press brought it in), so it takes focus on
   arriving here, **except** on a touch device from a template (the name
   is already there, so the keyboard stays down): there focus goes to
   `Back`. On iOS every device is a touch device, so: Start empty → focus
   the Name field (keyboard up); a template → focus `Back`. Pressing
   `Make the area` with a blank name shows the field error `Give the area
   a name` and focuses the field. The name is trimmed and clamped to 100
   graphemes and 200 UTF-8 bytes (`cleanName`, over 05's `clampText`).
2. For a template with any rows: `CheckboxList(legend: "Its trackers")`,
   one checkbox row per preset in the template's order (label the
   preset's name), every row ticked; a preset you already have (a live,
   non-space tracker of the same substrate and name, 08's
   `existingForPreset`) joins the area instead of a second one being made,
   and its row's description says so: `You have {name}: it joins the
   area.` (08's `templateDraft`). Rows are inert while busy. Vectors (node,
   the default fixture; scratch `v3.mjs`): Farm and Kitchen `You have
   Water: it joins the area.`, Garden `You have Garden log: it joins the
   area.`, Art, Film and TV and Listening `You have Mood: it joins the
   area.`; with `--variant workouts`, Running `You have Running: it joins
   the area.` and Cycling `You have Cycling: it joins the area.`.
3. **Who can see it** (h3, D-35), only when a ticked new row has no default: a
   health tracker, or a workout's heart rate while the workout would be
   Public (`NewAreaDraft.picks`, 08's `Areas.templatePicks`). A line each, its
   name and a menu on `Choose` (`WhoSelect`), then `VISIBILITY_MEANS`. `Make
   the area` with one unpicked makes nothing, says `Pick who can see {Sleep}
   to go on.` and goes to it.

Foot: `Back` (secondary, inert while busy; returns to step 1 with focus on
the chosen card, keeping the name and ticks if the same choice goes on
again) and `Make the area` (primary, full, busy `Making the area`).
Choosing a different card and `Next` re-seeds the name and the checklist.

**Make the area**: a template → `store.seedArea(name:, draft:)` (the new
trackers one at a time, then the area in the template's order; a template
with nothing ticked is an empty area with its name); Start empty →
`store.createArea(name:)`. Both are offline-first and return the folder
(nil without an account: then nothing more happens). On a folder: dismiss
the sheet and `openArea(folder)`: **no toast**, the area's page is the
confirmation.

### 3.3 An area's page: entry and route resolution (`Area.jsx`)

Your own folder's permalink, `/profile/:actor/app.ethogram.folder/:rkey`,
reaches 11's `RecordRoute` as `.area(uri:)`; this file draws it
(`AreaRouteView`). Reached from an area's heading on Trackers grouped by
area, from New area, and from a link. It is a page further in from
Trackers: the back button reads `Trackers` and leads to Trackers grouped by
area (`useBack(AREAS_PATH, "Trackers")`, `AREAS_PATH` =
`/trackers?group=folder`). Signed out the address is the sign-in (D-22),
so this screen never draws without an account. Resolution, first match:

| Condition | Draws |
|---|---|
| no URI yet (a handle in the link): `.resolving`, `.ready` or none | **Waiting** |
| the handle didn't resolve: `.missing` | NotHere: `No account has that handle`, `The link may be mistyped, or the handle may have changed.`, why `gone` (with `All trackers`) |
| `.offline` | NotHere: `This area needs a connection`, `It opens once you’re back online.`, why `offline` |
| `.failed` | NotHere: `This area didn’t load`, why `failed`, Try again → 11's `RecordUriState.retry()` |
| the folder is someone else's | no page: replace with their profile (`.profile(actor: actor ?? did)`; D-27 has no page for others' areas yet) |
| yours, not held: `missingState(store, online)` (05) `.wait` | **Waiting** |
| `.offline` | NotHere: `This area isn’t on this device yet`, `It needs a connection to load. It will open once you are back online.` |
| `.failed` | NotHere: `This area didn’t load`, with `TryAgainButton` (§1.5) |
| `.gone` | NotHere: `This area is gone`, `It may have been deleted, here or on another device.`, and `All trackers` (secondary, `sm`, to Trackers grouped by area) |
| held | the page (§3.4) |

"Held" means a folder in `store.folders` with that URI that is one of your
areas (08's `isAreaFolder(f, did:)`). **Waiting**: the header with Back,
its title a 180×26 skeleton (radius 10) whose accessibility label is
`Area`, over a `Loading(label: "Loading the area")` of three
`SkeletonRow`s. **NotHere** (`MissingRecordView`, §1.5): the title `Area`
in the header, the card's title and line as above, announced when it
replaces Waiting. While yours isn't held and `store.status == .error`, the
screen registers with `LoadErrorCenter` (§1.5).

### 3.4 Layout (`AreaPage`)

Top to bottom, the Trackers list's measure (760 pt on iPad):

1. **Header** (`ScreenHeader`, no sync words in it): Back (`Trackers`);
   the back row's end holds `Edit` / `Done` (text, `sm`; shown unless the
   area is empty, item 6: so also when it only sets private trackers
   aside, and always while editing) and a `MoreMenu(label: "More for
   {name}")` with `Edit details` (edit icon), `Open on Trackers` (arrow
   right) and, separated, `Delete area` (close icon, `.destructive`). The
   title is the area's name (fallback `Area`), the screen's one `h1`;
   under it its description when it has one.
2. **Phone only: the sync words** on their own line under the head (11's
   `SyncStatus(layout: .phone)`), since beside Back, Edit and More they
   would run off a 390 pt screen; on iPad they are in the sidebar.
3. **The load line** (`LoadNoticeView`, §1.5): `This area may be out of
   date.` with Try again after a refresh that failed (only when
   `status == .ready`; a failed first load is the app's toast).
4. **The reading** (one line, 13/18 `dim`): 08's `areaReading` over what
   the page draws plus the private trackers set aside: `5 trackers and 1
   challenge`, `1 tracker`, `2 challenges` (a project counts as a
   tracker); nothing for an empty area, and nothing when only private
   trackers are set aside (their line says it) (node vectors, scratch
   `v2.mjs`).
5. **The members**, in the area's order (`useArea().drawn`, below), on one
   `surface` card, as a list labelled by the title: each tracker or
   project as the Trackers list draws it (`TrackerListRow`, §2.5: its
   reading, its one-tap action, its metric lines; an archived one its
   date), each challenge as Groups and challenges does (13's
   `ChallengeRow(item:, now:, myDid:, compact: true)`, drawn to
   `TrackerRow`'s measure so the rows line up; a challenge row still
   loading is a `SkeletonRow`; one that can't be read is 13's
   `UnreadRow(compact: true)`). A challenge `useChallengeList` doesn't
   hold is neither drawn nor counted, but keeps its slot on every save.
6. **Empty** (nothing drawn and nothing set aside): `EmptyState(title:
   "Add trackers to this area")` with a secondary `Add` (plus icon)
   opening the Add sheet; no `Edit` in the header then.
7. **The lock line**, when any drawn tracker is in the personal space:
   `PrivacyNote(kind: .space, notEncrypted: SPACE_COPY.notEncrypted)` with
   08's `privateMembersLine(names, description: hasDescription)`:
   `Resting pulse is kept in your private space. The area’s name is in the
   public record.`; two or more `Resting pulse and Sleep are kept …`; with
   a description `The area’s name and description are in the public
   record.` (names in drawn order, `Untitled` for a nameless one; 06's
   `namesWords`: `Water, Sleep and Run`, five names `a, b, c and 2 more`).
8. **Set aside**, when private trackers can't be drawn here: one line,
   08's `areaPrivateWords(n, partsLoading ? .loading : .unavailable)`
   (its `PartsHold`, C-174):
   `1 private tracker isn’t available here.`, `2 private trackers aren’t
   available here.`, `1 private tracker hasn’t loaded yet.`, `2 private
   trackers haven’t loaded yet.` (`partsLoading` = 02's
   `areaPartsState.reachable && !privateRead`).
9. A polite status (announced, not drawn) for moves and adds (§3.5).

`useArea(uri, now:, did:)` (port: `AreaViewModel`, app target, over 02's
store and 08's pure rules; 13's `ChallengeListModel` for the challenge
rows) gives `folder`, `part` (02's `folderPartOf`), `gate` (02's
`areaGateFor`: `.ready`, `.loading`, `.unavailable`), `model` (08's
`areaMembers(folder, part, trackers:, challenges:, privateRead:)`),
`drawn`, `items`, `candidates(query)`, `add(uris)`, `remove(uri)`,
`move(uri, ±1)`, `saveDetails(name:, description:)` and `deleteArea(leave:)`.
Every edit reads the area as it is at that moment (the store's folder, its
part, the challenge rows), so two quick edits never undo each other; it
starts from 02's `areaMembersOf(folder).order`, or, before a whole load
this session (`loadedAt == nil`), from 08's `joinedOrder(folder, part)`
alone, since a member the store doesn't hold yet may only be unread
(architecture rule 9).

### 3.5 Edit (the page's own mode)

`Edit` turns the member list into an ordered list (accessibility label
`{name}, in order`); `Done` turns it back. Each row (min 58 pt, padding
7/0/7/6, a hairline under every row but the last): a 32 pt
`RowIcon` (a tracker's colour and glyph; a challenge's colour and 13's
`ChallengeIcon`, or a neutral trophy when the challenge isn't read), the
name (16/22 at 700), and three bare 44 pt buttons: `Move {name} up`
(chevron up), `Move {name} down` (chevron down), `Remove {name}` (close).
At the ends Move up / Move down stay focusable but inert (the web's
`aria-disabled`; §Conventions). Under the list, an outline `sm` button `Add
trackers and challenges` (plus icon) opens the Add sheet. A member's name:
a tracker's name or `Untitled`; a challenge's title or `Challenge`, `A
challenge that’s gone` when its record is missing, else `A challenge you
joined`.

- **Move** (`useArea.move`): among the drawn members only (the members not
  drawn keep their slots; 05's `folders.moveMember(members, from, to,
  isShown)`, not `boardGroups.moveMember`), written at once through
  `setAreaMembers`. Announces `{name} moved to {i} of {n}.` (polite, `n`
  the drawn count) and keeps focus on the pressed button (at an end it
  stays, inert). Native: the rows can be dragged too (`.reorderable()` in a
  `.reorderContainer`, since the page is a scroll view; there is no `List` and
  no `EditButton`), and keep the two buttons as `accessibilityActions` ("Move up",
  "Move down") on each row so VoiceOver and Switch Control get the same
  one-step moves and the same announcement.
- **Remove** (`useArea.remove`): written at once; toast `Removed {name}
  from {area}.` (info, 6 s, `Undo` puts it back in its old slot, unless it
  is already back). The member's toast name falls back to the challenge's
  title, `The challenge`, or `It`. Focus then goes to the next row's
  `Remove`, else the previous row's, else `Add trackers and challenges`.
- A members write the store refuses (02's `setAreaMembers` returning `ok:
  false`) changes nothing here: the store says why (08's
  `privateUnsavedWords`).

### 3.6 More, and the three sheets (`AreaSheets.jsx`)

**Add to {area}** (`AddSheet`, from Edit's `Add trackers and challenges`
or the empty state's `Add`): title `Add to {area}`. A
`SearchField(size: .sm, label: "Search trackers", placeholder: "Search
trackers")` (the web focuses it on open except on a touch device or with
nothing to add: on iOS it never takes focus on open, VoiceOver starts at
the title); then a `CheckboxList` whose legend is hidden but read,
`Trackers and challenges to add to {area}`: one row per candidate (08's
`areaCandidates(order, trackers:, challenges:, partSpace:, query:)`: your
live trackers that may join, then the public challenges, your own and
those you joined, not in the area yet, matching as Trackers' search does);
a tracker in your personal space is offered only while the gate is
`.ready` (`partSpace` is nil otherwise). Row label the name, `A challenge`
or `Untitled`; description `Private space` for a personal-space tracker,
`Challenge` for a challenge. A search with no match: `Nothing matches
“{query}”.` (a polite status); nothing to add at all: no search field
and no list, only `Everything you have is in this area.`. Foot: `Cancel`
and the primary, full, `Add {n}` (`Add` and inert with none ticked; busy
`Adding`). Each opening starts afresh. Adding appends the ticked ones in
the order offered (`useArea.add`); once the write is accepted the page
announces `Added {names} to {area}.` (06's `namesWords` over the names, read
before the store changes: `Added Run, Swim, Ride and 2 more to Body.`) or,
when any is nameless, `Added {n} to {area}.`, and the sheet closes (it
closes after a refused write too, the store having said why); no toast.

**Edit details** (`DetailsSheet`): title `Edit details`; `ConceptField(label:
"Name", maxLength: 100)` (the web focuses it on open except on a touch
device: on iOS it doesn't), `ConceptTextArea(label: "Description", note:
"optional", maxLength: 1000, rows: 3)`; a blank name shows `Give the area a
name` and focuses the field. Foot `Cancel` and `Save` (busy `Saving`). Save
trims and clamps both (`cleanDetails`: name 100 graphemes and 200 bytes,
description 1000 and 2000) and calls `store.updateFolder(folder, name:,
description:)` (an emptied description is taken off the record); the sheet
closes only when the write is accepted (a refusal leaves it open, the
store having said why). No toast: the head shows the new words.

**Open on Trackers**: switch to the Trackers tab grouped by area with the
area's folder URI as a one-shot hint (§2.8: scroll to its heading and focus
it).

**Delete the {area} area?** (`DeleteSheet`): description `Its tracker
stays, with everything logged. Only the area goes.` (one tracker) / `Its
{n} trackers stay, with everything logged. Only the area goes.` / `Only the
area goes.` (none), counting the drawn trackers and projects plus the
private ones set aside. Foot `Keep it` (secondary) and `Delete area`
(primary, full, busy `Deleting`). Delete (`useArea.deleteArea`) **leaves
the page first** (replace it with Trackers grouped by area, so it never
draws the area as gone), then `store.deleteFolder(folder)` (the folder and,
where the gate is `.ready`, its part), then toasts `Deleted the {name}
area. Its trackers are still here.` (info, 6 s, `Undo` →
`store.restoreArea(snapshot)`).

### 3.7 States and accessibility

- The page's states are §3.3's; a refresh that failed is the load line
  (§3.4 item 3); offline the page works as normal (every edit is OFF).
- One `h1` (the name); the member list is labelled by it; Edit's list by
  `{name}, in order`. The reading, the lock line and the set-aside line are
  plain text after the list.
- `Edit` / `Done` is a plain button (the web gives it no pressed state);
  after `Done`, keep focus on it.
- Every announcement (`{name} moved to {i} of {n}.`, `Added … to {area}.`)
  is an `AccessibilityNotification.Announcement` (polite).

---

## 4. Trackers, the board (D5 phone, DD3 iPad; `Board.jsx`, `BoardTile.jsx`, `utils/boardTiles.js`)

### 4.1 Entry

The `Board` segment of the Trackers tab (`/trackers/board`). The default
board, "Your trackers", draws every live tracker as a tile drawn to fit what
it tracks, grouped like the list. Custom boards (D-4, §5) are picked from
the same screen (`boardKey`). On a phone a tile opens the tracker's page; on
iPad selecting a tile opens the inspector beside the board.

### 4.2 Layout, phone (D5, DD3-phone)

1. Header and List | Board switch as §2.2 (the switch shows `Board`
   selected).
2. Tools:
   - when you have at least one custom board: a row with the board picker
     (`SelectMenu(look: .bare, label: "Board")`, options `Your trackers`
     then each board by name, oldest first) and `+ New board` (text, sm);
   - always: a row with the week select (`SelectMenu(look: .bare, label:
     "Show")`, options `This week` / `Last week`) and the group select
     (phone form, §2.2).
3. The groups, 24 pt apart: each with a heading row (title display 19/24
   at 800 = `--fs-section`, `.isHeader`; meta beside it 14/20 at 600 `dim`, baseline-aligned,
   wrapping): a check-in group's meta (`20:30 · 6 to go`); a finished
   check-in reads `Done {07:12}`, as the list's fold does without its
   count (`Done at` until 2027-01-01); no heading for the single unnamed
   group (label `Your trackers`). Under each, a `Board` grid (two columns,
   10 pt apart) of tiles (§4.4).
4. With **no custom boards yet**, `+ New board` sits at the end of the
   board instead of in the tools.
5. Grouped by area, the board calls `useTrackerGroups(group)` **without**
   `withEmpty`: an empty area is not drawn; its headings are plain text
   (only the list's link to the area's page), and there is no `New area`
   here (areas are made on the list and changed on their page, §3). An
   area's personal-space trackers group by its private part as on the list
   (§2.4).
6. The load line (`LoadNoticeView`) sits above the tools exactly as on the
   list (§2.2 item 3), except while a linked board is pending (§4.5).
7. **Every tracker archived** (no live tracker, at least one archived, no
   search) on the default board: the tools are only the board picker, and
   only once you have a board; no week select, no group select and no `+
   New board` (in the tools or at the board's end). The content is §4.5's
   card.

D5 also draws `Arrange` at the right of the tools on the default board; the
build offers Arrange only on custom boards (the default board's order
follows the grouping). Keep the build's behaviour.

### 4.3 Layout, iPad (DD3)

- Header as §2.3 with `Board` selected.
- One tools row: the board picker (`SelectMenu(look: .outline, label:
  "Board", lead: "Board")`, only once you have a board), `Group by` (outline),
  `Show` (outline, lead `Show`, `This week` / `Last week`), then `+ New
  board`.
- The groups: heading with meta beside it (DD3 "Evening check-in  20:30 ·
  6 to go"), then the tiles in as many ≥220 pt columns as fit, 14 pt apart.
- Selecting a tile opens the **inspector** (§4.6) as the trailing column
  (`.inspector(isPresented:)`, `.inspectorColumnWidth(340)`); the selected
  tile takes the selected ring.

### 4.4 A tile (`BoardTile` → `Tile`; TrackerKit `BoardTiles.tileModel`)

`tileModel(tracker, entries, now:, weekOffset:, ctx:, liveSeconds:)` →
`TileModel(kind, value, unit, meta, metaShort, note, deskNote, caption,
chart, action, summary, compact)`. The screen maps it to `Tile(...)` and the
chart:

| `kind` | Chart | Phone | iPad |
|---|---|---|---|
| `bars` | `MiniBars(values, labels: phone ? letters : nil, longLabels, todayIndex, pending, format)`, height 72 on a phone row tile, else 52 | wide: `span 2`, `layout .row`, `valueSize .xl` | `size .lg`, column |
| `ring` | `Ring(value, max, size: 80 phone / 84 iPad, label)` | half | tile |
| `boxes` | `DayBoxes(days, size: phone .sm / iPad .md)` (`valueSize .lg`) | half | tile |
| `steps` | `DayBoxes(days, columns, size: .sm, noun: "steps")` | half | tile |
| `line` | `MiniLine(values, labels: phone only, min, max, pending, baseline, height: 56 phone / 70 iPad)` | wide: `span 2`, `size .auto` | tile |
| `trend` | `TrendLine(values, format, label)` | half | tile |
| `split` | `HBar(segments, label)` stacked | half | tile |
| `session` | `TileSession(when, rows)`; a workout with routes on whose newest row carries a route (`chart.route`): `RouteFigureView(polyline, label, size: .md, tone: .tint)` (§7.12) in place of the rows | half (compact figure instead, below) | tile |
| `quote` | `TileQuote(text, when)` | half | tile |
| `text` | none | half | tile |

Mapping rules (exactly as `BoardTile.jsx`):

- `title` = the tracker's name (`Untitled`); `offProfile` = visibility is
  off your profile (eye-slash; the tile's label gains `, off your profile`).
- `meta`: a phone half tile shows **no** meta; a phone wide tile shows
  `meta`; iPad shows `metaShort ?? meta`.
- `value`/`unit`: the model's, or on a phone half tile with a `compact`
  figure (datasets): `compact.value`, `compact.unit`, `compact.caption`,
  and **no chart**.
- `valueSize`: `.xl` for a phone bars row tile, `.lg` for boxes, `.sm` when
  the value is longer than 6 characters, else `.md`.
- `note`: phone `note`; iPad `deskNote ?? note` (`deskNote == ""` drops it:
  DD3's Run shows the figure and the bars only).
- `action`: a counter's plus (`TileAction(label: "Add {step} to {name}",
  icon: .plus)` → `store.stepCounter(t, toStored(step, scale) || 1)`); only
  this week, not archived, not connected.
- `linkLabel`: iPad `"{name}. Show in the panel"`; phone none, so the link
  is named by its visible title (the hidden `, off your profile` is the
  eye-slash's words, read right after the link). The figures are the
  tile's own words (value, unit, meta, note, caption) and its chart's text,
  each read once after the link; the model's `summary` is still produced
  but the board no longer reads it.
- `size`: phone `.md` (or `.auto` for a wide non-row tile); iPad `.lg`.
- On a phone the tile is a `NavigationLink(value: .tracker(uri))`; on iPad
  a button that selects it (a Command-, Control- or Shift-click, or a
  non-primary button, opens the page instead, matching the web's modifier
  check `metaKey || ctrlKey || shiftKey || button > 0`). SwiftUI's
  `.onTapGesture` takes no modifier filter: attach
  `.simultaneousGesture(TapGesture().modifiers(.command).onEnded {
  openTracker(uri) })` (and the same for `.control`/`.shift`) beside the
  plain selecting action.

The words the model produces (TrackerKit must reproduce these exactly; all
from `boardTiles.js#tileModel`):

- project: value `{done} of {total}`, caption `Next: {title}` (`Next: a
  step`) or `Every step is done`; no steps: note `No steps yet`.
- time: value `{1h 06m}` (this week, including a running session); with
  categories a `split` (top three, `Other` for none) and caption `{Top}
  {pct}%`; else `bars` of minutes per day.
- list: a `quote` of the last entry's title, note, choice or `A
  {note|entry|pick}` (cut at 140 with `…`), `when` = `Today` /
  `Yesterday` / weekday / short date; meta `{n} {notes} this week` /
  `last week`; nothing yet: note `No notes yet` (or `No entries yet`,
  `Nothing picked yet`).
- dataset: meta `{n} of {t} this week` (weekly streak goal) or `{n}
  session(s) this week`; `session` chart of the last session's first three
  rows (`rowWords`, e.g. `Squat 5×5 · 80 kg`); compact `{n}` + `of {t} this
  week` / `this week` + caption `Last session {yesterday}`; nothing yet:
  note `No sessions yet`.
- dataset · workout (P8.5, `workoutTile`, 05): in its sport's words. Meta
  `{n} {runs} this week` (or `{n} of {t} {runs} this week` under a weekly
  streak goal; `last week` for an earlier week); value and unit the week's
  distance (`27.5` `km`), or under a weekly distance reach `{x}` `of
  {target}`, none under a streak or while a private distance waits; the
  `session` chart is the newest session's rows in the row's line (05's
  `rowFigure`: `6.1 km · 31:47 · 5:13 /km`; `A {run}` when a row has no
  figure), or its route when routes are on (`chart.route.label`: `Route of
  the run yesterday, 6.1 km`, `Route of the ride on Friday, 55.6 km`, a
  private one from its part); compact `{27.5}` + `km this week` (or `of
  {t} {runs} this week`, `{n} {runs} this week`) with caption `Last {run}
  {yesterday}`; nothing yet: note `No {runs} yet`. Vectors (node, metric,
  `--variant workouts` and `routes` with the personal space read, 18 Oct
  2026 20:20; scratch `v1.mjs`): Running value `27.5` unit `km` meta `4
  runs this week` compact `27.5` `km this week` caption `Last run
  yesterday`; Cycling `83.6` `km`, `2 rides this week`, `Last ride Friday`;
  Pool swims `2,200` `m`, `1 swim this week`, `Last swim Wednesday`; with
  `--variant routes --spaces off` Cycling's chart is the rows again (no
  route anywhere).
- Every measured figure on a tile prints in the viewer's system (07's
  `figures.js`), as on a row (§2.5).
- game: value `{n}`, unit `played`, caption `Record {3–1}` (`recordLine`).
- number · counter: with a pace target this week, a `ring` labelled `{n}
  of {target} {unit} today`; else `bars`, value today's (`{n}`) with note
  `Today. {total} {unit} this week`.
- number · toggle: `boxes`; with a streak goal value `{n}` unit `day
  streak` (`week streak`, `month streak` by its cadence); else value `{kept}` unit `of {n} day(s)`.
- number · rating: `line`, meta `Average {3.3} · not rated today` (first
  letter capitalised), metaShort `Average {3.3}`, baseline at the mean,
  pending dot today when not rated.
- number · amount with a summed reach goal: `bars` with the dashed pending
  bar for what is left today (only this week, today empty, and the gap fits
  a day or week); value `{14.1}`, unit `of {20} km`, note `{5.9 km} to go`
  (+ ` today`/` this month` for a non-weekly period) or `Goal reached`;
  last week of a non-weekly goal: the week's total, no target.
- number · amount with another reach/limit goal: `bars`, value today's or
  the engine's figure, unit `of {target} {unit}`, note `today` / `average
  this week` / `this week` …
- number counting another app's records: `bars`, value today's, unit from
  `unitFor`, note `Today. {n posts} this week`.
- number · Books or Films with no goal (P10, D-31; 14's
  `Library.libraryTile`, 14 §2.7; no artboard): kind `text`, no chart, no
  meta, no caption, no action; value this year's count, unit `{books} this
  year` (`book`, `films`, `film`), note the head's note without its full
  stop (`{1} this month`, `None finished this month`, `None watched this
  month`, `Nothing finished yet`, `Nothing watched yet`), summary `{name},
  {5} {books} this year. {1} this month.` (the head's note whole). The week
  the board shows doesn't change it (`weekOffset` reads the same year), and
  it never says `automatic`. With a goal it is the amount's tile above.
  Vectors (check-library.mjs line 360, `TZ=America/Los_Angeles`, now 17
  Dec 2026 18:30): two books this year, one in December → value `2`, unit
  `books this year`, note `1 this month`, chart none, summary `Books, 2
  books this year. 1 this month.`; `weekOffset: 1` still `2`. The preview's
  `--variant library` (18 Oct 2026 20:20 BST, `TZ=Europe/London`; scratch
  `12b/lib-fixture.mjs`): Books `{ kind: text, value: "5", unit: "books
  this year", meta: "", metaShort: "", note: "1 this month", caption: "",
  chart: nil, action: nil, summary: "Books, 5 books this year. 1 this
  month.", compact: nil }`, the same last week; Films `9`, `films this
  year`, `3 this month`, `Films, 9 films this year. 3 this month.`; with
  no entries `0`, `books this year`, `Nothing finished yet`, `Books, 0
  books this year. Nothing finished yet.` (Films `Nothing watched yet`).
- number · measurement: `trend` of this month's readings, value the latest,
  meta `+{0.6 kg} this month` / `−{0.6 kg} this month` (a real minus sign)
  / `No change this month`; nothing yet: note `Nothing logged yet` (kind
  `text`).
- **The pace** (P9.2, D-30; no artboard, spec §6 "Pace toward a goal"):
  on this week's tile only (not `weekOffset != 0`, not archived), a goal
  with a date or checkpoints says the same `paceClause` as its row (§2.5;
  `line:` the tile's `unit`): after what is left when the note ends ` to
  go` or ` to lose` (`{1 books to go}, on pace`); as the note, first
  letter capitalised, when there is none and the kind is `bars`, `boxes`,
  `trend`, `text` or `ring`, or the tracker is a game; else as the caption
  when there is none (a journal's, a form's, a workout's); and `, {pace}`
  ends the summary. A total in all that counts from its start reads
  `since {Nov 1}` where it read `so far` (`Films, 4 of 12 films since Nov
  1, …`), its value only the entries since that day; a weekly total never
  says since. Vectors (the same check-trackers.mjs group as §2.5, lines
  1583 to 1721; scratch `12a/rows-bench.mjs`): Books note `1 books to go,
  on pace`, summary `Books, 23 of 24 books so far, 1 books to go, on
  pace`; behind `5 books to go, 3 books behind the pace`; on 5 Jan 2027
  `1 books to go, past Dec 31, 2026`; last week's tile no note and the
  summary `Books, 1 books last week`; an archived tracker no pace; a weight
  (`text`) note `1.9 kg behind the pace`, summary `Weight, 78.0 kg, 1.9 kg
  behind the pace`; a journal (`quote`) caption `1 note behind the pace`,
  or `On pace`; a time tracker (`bars`) note `11h 53m behind the pace`; a
  toggle past its date note `72 days to go, past Dec 10`; a form whose
  goal reads a private column, no pace until the parts are read, then
  caption `476 reps behind the pace`; Films counting from 1 Nov value `4`
  unit `of 12 films`, summary `Films, 4 of 12 films since Nov 1, 8 films
  to go, 2 films behind the pace`; counting everything `8`, `Films, 8 of
  12 films so far, 4 films to go, on pace`; no `startDate`, since the
  tracker's own start: `3`, `Films, 3 of 12 films since Nov 15, 9 films to
  go`. `--variant pace` at 18 Oct 2026 20:20 (scratch
  `12a/pace-fixture.mjs`): Books `bars`, `15` `of 24 books`, note `9 books
  to go, on pace`; Sketchbook `quote`, caption `4 notes behind the pace`;
  Films `bars`, `9` `of 12 films`, note `3 films to go, past Oct 8`,
  summary `Films, 9 of 12 films since Jul 10, 3 films to go, past Oct 8`.
- `summary` (the tile in one sentence), e.g. `Run, 14.1 of 20 km this
  week, 5.9 km to go`, `Meditate, 13-day streak, 5 days done this week`,
  `Mood, average 3.3 this week, not rated today`. Port it with the model
  (05's, and the check scripts pin it); no screen in this file reads it at
  HEAD (the tile link is named by the tracker, above).

### 4.5 States

- The same `ListState` as the list for error, loading and no trackers
  (§2.7, the phone's no-trackers card offering only `Show me ideas`), and
  the same `LoadErrorCenter` registration while `status == .error`.
- Searching with no match: `No trackers match` (as §2.7).
- **Only archived trackers**: title `Your tracker is archived` (one) /
  `Every tracker is archived`, message `Unarchive one to see it here.`;
  button `See it in the list` (one) / `See them in the list` (secondary) →
  switch to List with the Archived disclosure open (`openArchived = true`).
  The tools are §4.2 item 7's.
- **A linked board not here yet** (a `boardKey` that names no board in the
  store; `useDashboardBoard`'s `pending`, §5.1), in place of the tools and
  tiles:
  - `.wait`: a `Loading` labelled `Loading the board` holding the board's
    own grid of four tile skeletons (radius `--r-card`, a tile's height:
    150 pt on a phone, 140 pt on iPad), so nothing reflows when the tiles
    land;
  - `.offline`: `MissingRecordView(why: .offline, title: "This board isn’t
    on this device yet")`, message `It needs a connection to load. It opens
    once you’re back online.`;
  - `.failed`: `MissingRecordView(why: .failed, title: "This board didn’t
    load")` with `FAILED_LINE` and Try again;
  - both with the way on `Show your trackers` (secondary, small) → the
    default board (`boardKey = ""`).
- A custom board picked: §5.

### 4.6 The inspector (iPad; DD3 right)

`InspectorPanel` inside `.inspector(isPresented: $selection != nil)`:

- head: `RowIcon` (the label's solid with the glyph), title = the
  tracker's name (`Tracker`), `titleFocusable` (VoiceOver focus lands on it
  when it opens), actions: `Edit` (secondary `sm`, label `Edit {name}`) →
  `openTrackerSettings(uri)`; a close button (`Close panel`).
- body: `TrackerBodyView(tracker, compact: true, headingLevel: 3)` (§7.3:
  the figure, its bar marked where the pace stands, the metric rows
  (§7.11, compact), Pace and Checkpoints with their actions, their rows
  `.sm` (§7.14), the month small, the about rows, `Recent`; never a
  workout's route, its Best or a form's last session; a Books or Films
  tracker shows the figure, the metric rows, Pace and Checkpoints when it
  has a plan, and the about rows with `Kept in`: no month, no `Recent` and
  no shelf, which is the page's alone, §7.3), then
  a text button `Open {name}’s page` → `openTracker(uri)`. The body fades
  at its top and foot while more is hidden there through 10's
  `InspectorPanel` (`.scrollEdges()`, 10 §6.5, §9.2); nothing here adds it.
- foot (pinned): `TrackerFootView(size: .md)` (§7.4): DD3 "5 km" + "Log a
  run"; a Books tracker's `Add a book`, a Films tracker's `Log a film`.
- Behaviour: selecting the selected tile again moves VoiceOver focus to the
  inspector title; a selection that disappears (deleted, archived,
  searched away) closes the panel; Esc closes it; closing returns VoiceOver
  focus to the tile that opened it (`@AccessibilityFocusState` keyed by
  tracker URI), else the screen title. Selection is cleared when a custom
  board is shown or the size class becomes compact.

### 4.7 Accessibility

Each tile is a container (`.accessibilityElement(children: .contain)`):
first its link (a button on iPad, a link on a phone) named by `linkLabel`
or, with none, the title, with `.isSelected` when selected; then the tile's
words and its chart's text, each read once; the counter's plus is a
separate element. Group headings are headers; each grid is a container
labelled by its heading. Charts carry their text alternatives (§6).

---

## 5. Custom boards and their charts (D-4, P6.8; `screens/boards/*`, `useDashboardBoard`, `utils/dashboard.js`)

### 5.1 Model

- `boards = liveBoards(store.dashboards)` (not archived, oldest first).
- `dashboard = boardForKey(boards, boardKey)`; for a key that names no
  board, `why = TrackerPage.missingState(store, online:)`: only `.gone` (a
  whole load came back without it: `status == .ready` and `loadedAt` set)
  falls back to the default board (`boardKey = ""`); until then `pending =
  why` (`.wait`, `.offline` or `.failed`) and the screen draws §4.5's
  pending state, so a cold link or a failed load never drops the board.
  `pending` is nil once the board is found or the key is empty.
- Writes (all OFF, public repo): `createDashboard(title:)` (stamps
  `visibility: "unlisted"`, `widgets: []`, prepends to `store.dashboards`),
  `updateDashboard(d, title:)`, `deleteDashboard(d)` (its widgets go too:
  every widget the board lists or that names it),
  `createWidget(dashboardUri, fields)` (appends the new widget's URI to the
  board's `widgets`; returns nil and toasts, tone `error`, `Trackers in a
  private space can’t be added to a dashboard yet.` (curly apostrophe) for
  a space tracker), `updateWidget(w, fields)` (the **same** refusal and nil
  when `fields.tracker` names a space tracker; returns nothing on success),
  `deleteWidget(w)` (also drops it from the board's `widgets`),
  `reorderWidgets(d, uris)` (= `updateDashboard(d, widgets: uris)`).
- Every chart's words take the minute the board draws with:
  `Dashboard.widgetTile(w, t, entries, now:)`, and the share payloads
  `boardSharePayload(…, now:)` / `chartSharePayload(…, now:)` take the same
  `now`, so a post says what the tile showed.

### 5.2 Board controls (`BoardControls.jsx`, `BoardSheets.jsx`)

- **Board picker** (once a board exists): options `Your trackers`, then
  each board (`boardName`: its title, else `Untitled board`).
- **New board** (text button `+ New board`) → `BoardNameSheet(new)`.
- **The board's ⋯** (`MoreMenu(label: "More for {board}")`, only on a
  custom board): `Rename the board`; `Share to Bluesky` (only when
  `boardSharePayload` is non-nil: at least one public chart with a figure;
  opens the composer, file 11 §2.9); `New board`; separated, `Delete the
  board` (destructive).
- Opening any of these sheets first drops a pending chart Undo toast
  (`BoardUndo.drop()`).
- `Share to Bluesky`'s payload is composed in the viewer's units (D-25),
  so it is recomputed when the Units setting or the signed-in account
  changes (the web keys its memo on `viewerSystem()` and `viewerDid()`, 07;
  natively, observe the store's units viewer).

`BoardNameSheet`:

- Title `New board` / `Rename the board`; field `Name`, placeholder
  `Weekly review`, max 200, focused on open, return key "done".
- Errors (`boardNameError`, shown after a first try): `Give the board a
  name.`; `Keep it to 200 characters.`; `“Your trackers” is the board every
  tracker is on. Pick another name.`; `You have a board called “{name}”
  already.`
- New board only: `PrivacyNote(kind: .offProfile)` `Boards are kept off
  your profile. Like everything you log, they can still be looked up.`
- Foot: `Cancel`, primary `Make the board` / `Save` (busy `Saving`).
- After New: switch to the new board and move VoiceOver focus to the board
  picker.
- Seed the name once per opening (a store reload must not overwrite typing).

`DeleteBoardSheet`: title `Delete {board}?`, text `{It has no charts.|Its
chart goes with it.|Its {n} charts go with it.} Your trackers and everything
you have logged stay as they are.`; foot `Cancel`, primary `Delete the
board` (busy `Deleting`); after: back to `Your trackers`, focus the picker.

### 5.3 One board (`DashboardView.jsx`)

- Tools row: the picker; on iPad `+ Add a chart` (secondary sm) when the
  board has charts; at the end `Arrange` / `Done` (text, only with 2+
  charts and no search) and the board's ⋯.
- Body:
  - no charts: `EmptyState(title: "No charts on {board} yet")` with `+ Add a
    chart` (secondary);
  - searching (the header field narrows charts by their name or their
    tracker's) with no match: `No charts match` (announced), `Nothing
    called “{query}” on {board}.`, `Clear search`;
  - arranging: `ArrangeList` (§5.5);
  - else the charts as tiles on a `Board` grid labelled by the board's
    name; on a phone widths come from `phoneSpans` (lines, bars and
    calendars take the row; figures pair up; the last of an odd run of
    figures, including a lone one between wide charts, takes the row:
    `[wide, fig, wide, fig, fig, fig]` → `[2, 2, 2, 1, 1, 2]`, verified with
    node).
- On a phone, `+ Add a chart` sits under the grid (not while arranging).
  At 100 charts (`BOARD_MAX_CHARTS`) `Add a chart` stays focusable but
  holds (the `aria-disabled` rule of the conventions): a press toasts `A
  board holds 100 charts. Remove one to add another.` (info) and opens no
  sheet.
- Leaving a board (another key) resets Arrange and closes the chart sheet;
  Arrange ends by itself when fewer than two charts remain or a search
  starts.
- **Remove a chart** (from the chart sheet): `deleteWidget(w)`, then toast
  `Removed {heading}` (info, 6 s) with `Undo`, which re-creates the chart
  (`createWidget(dashboardUri, {tracker, type, title, config})`) and
  `reorderWidgets` it back to its old index (`placeChart`). One held Undo at
  a time (`BoardUndo.hold(id)`); opening any sheet over the board drops it.
  Focus then goes to the Edit of the chart now in its place, else the one
  before, else `Add a chart`, else `Done`, else the screen.
- Adding a first chart (the empty board's button is gone): focus the new
  chart's Edit.

### 5.4 A chart tile (`WidgetTile.jsx`; TrackerKit `Dashboard.widgetTile`)

`Tile(color: tracker's label or grey, title: heading, offProfile, meta,
value, unit, valueSize: value longer than 7 → .sm else .md, note, target:
open the tracker (none in the preview), action: TileAction(label: "Edit
the chart {heading}", icon: .edit) → the chart sheet, size .lg (preview
.auto), span: phone wide/pairing, iPad `deskWide` (a calendar over 14
weeks) ? 2 : 1)` with `ChartPicture(chart, alt, height: 56 phone / 64
iPad)`.

- `linkLabel`: `{heading}. Open {tracker name}` when the chart's heading is
  not the tracker's name (`Weekly distance. Open Run`); none when it is
  (the title names it). The figures are left to the tile's own words.
- A chart whose tracker was deleted: grey, no target, note `Its tracker was
  deleted. Edit the chart to pick another, or remove it.`
- **A chart that reads a private value** (P8.3, D-26; 05's
  `Dashboard.widgetReadsPrivate(widget, tracker)`: a form's private column
  or a total over one, or a goal-rate figure whose goal reads one; a count
  of rows and the goal line read none) while this device hasn't read the
  owner's private parts (08's `usePrivatePartsHold(tracker, entries)`):
  `.loading` → the value is an 88×28 `Skeleton` with the accessibility
  label `Loading`, and no meta, unit, note or picture; `.unavailable` → no
  figure, no meta, no unit, no picture, and the note `Kept in your private
  space, which isn’t available here.` (08's
  `PRIVATE_LOCK_WORDS.unavailable`), never `Nothing logged yet.`
  (architecture rule 9). The chart sheet's live picture is this tile, so
  it says the same. Space trackers still have no charts (`createWidget`
  refuses, §5.6); this is a public form's private column.
- `widgetTile` words: meta `Each day` (line) / `Each day|week|month|year`
  (bars) / `Categories` / `Choices` (split) / none (calendar, figure); note
  `latest`, `{total|average|best day|days logged}, {the last 30 days|the
  last 90 days|the last 6 months|the last year|all time}` (`RANGE_WORD`: 0
  → `all time`, 365 → `the last year`, 180 → `the last 6 months`, any
  other `n` → `the last {n} days`; a figure chart reads all time), a
  streak's sublabel, a rate's
  sublabel `{met} of {of} {weeks} met`; nothing logged: note `Nothing logged
  yet.` and no value; a rate with no answer: `{name} has no goal. Edit the
  chart to pick another figure.` or `{name}’s goal is met once, not each day
  or week. Edit the chart to pick another figure.`; `alt` (the picture's
  text): `Line of each day over {scope}: from {a} to {b}, goal {g}`, `{Each
  week}, {total}: {label} {value}, …. Goal {g}`, `Calendar of {n} weeks: {k}
  of {d} days logged, the most {top} in a day` (the `, the most …` tail
  only when something was logged and the busiest day's figure is not 1:
  "the most 1 entries in a day" says nothing "days logged" doesn't),
  `Nothing logged yet`. Vectors (node, the fixture at 18 October 2026, a
  90-day calendar): Garden log (one note a day at most) `Calendar of 13
  weeks: 15 of 91 days logged`; Run `Calendar of 13 weeks: 23 of 91 days
  logged, the most 10 km in a day`.

### 5.5 Arrange (`ArrangeList.jsx`)

An ordered list (label `Charts on {board}, in order`, max 760 pt) of rows
(min 64): `RowIcon` (the tracker's, or a grey alert when deleted), the
heading (16/22 at 800) over the kind word (13/18 at 600 `dim`) (`Line, each day`, `Bars, each
week`, `Calendar`, `Figure`, `Split`) plus ` · Tracker deleted`, then
`Move {heading} up`, `Move {heading} down` (bare, inert at the ends) and
`Edit` (secondary sm, label `Edit {heading}`). A move writes
`reorderWidgets` at once, announces `{heading} moved to {i} of {n}.` and
keeps focus. Native: also support drag to reorder (`.onMove` in an
always-editing `List`) with the same accessibility actions.

### 5.6 The chart sheet (`ChartSheet.jsx`)

A sheet (centred form on iPad), title `Add a chart` / `Change the chart`,
description `On {board}`.

Body (`chartPickList`: live trackers of a chartable kind, number, time,
list, dataset, by name; a space tracker is listed so the sheet can say why
not):

1. No chartable tracker (no other body; when adding, the foot is only
   `Cancel`):
   when every tracker that could be charted is archived
   (`Dashboard.archivedChartable(trackers) > 0`), `Every tracker is
   archived. Unarchive one to chart it.` if every tracker you have is
   archived, else `Your trackers that log a number, a time, a note or a row
   are archived. Unarchive one to chart it.`; otherwise `No tracker can be
   charted yet. Make one that logs a number, a time, a note or a row, and
   chart it here.`
2. The live picture (group labelled `How the chart will look`): a
   `WidgetTileView(preview: true)` of the draft, when there is no refusal.
3. Editing a saved chart of a tracker that may be posted: `Share to
   Bluesky` (secondary sm, share icon) → closes the sheet, then opens the
   composer (`chartSharePayload`); while the draft differs from the saved
   chart it stays focusable but inert with the note `Save the chart first,
   then share it.` A chart whose tracker is off your profile instead shows
   `{name} is off your profile, so this chart isn’t shared to Bluesky.`
4. `Tracker`: `SelectMenu(look: .sunken)` of the trackers (`{name} (private
   space)` for a space one). Picking another tracker resets the draft to
   what fits it (`defaultDraft`), keeping a typed name.
5. A refusal (`chartRefusal`) replaces the rest: `{name} is archived.
   Unarchive it to chart it.`; `{name} is a project. Its steps show on its
   page, not in a chart.`; `{name} can't be charted yet.`; for a space
   tracker `{name} is in a private space. Charts of private trackers can’t
   go on a board yet.` shown as a `PrivacyNote(kind: .space(notEncrypted:))`
   (ink tone) followed by the not-encrypted sentence; other refusals as an
   alert-icon line.
6. Otherwise:
   - `Chart`: `Segmented(kind: .radio)` `Line`, `Bars`, `Calendar`,
     `Figure` (`Area` offered only to a chart already saved as area);
   - dataset only: `SelectMenu(label: "What the chart reads", lead:
     "Reads")` with `Rows`, each numeric field, each total (rollup);
   - bars: `One bar for each` (`Segmented` radio `Day`, `Week`, `Month`,
     `Year`) and `SelectMenu(label: "Each bar shows", lead: "Each bar
     shows")` `Total`, `Average`, `Highest`, `Lowest`, `Latest`, `Days
     logged`;
   - figure: `SelectMenu(label: "The figure", lead: "Figure")` `Total`,
     `Average`, `Latest`, `Streak`, `Best day`, `Days logged`, and `{Days|
     Weeks|Months|Years} the goal was met` only when the goal is met per
     period (`ratePeriod`);
   - not a figure: `SelectMenu(label: "Over", lead: "Over")` `30 days`, `90
     days`, `6 months`, `1 year`, `All time`;
   - with a reach or limit goal that has a target and a line/area/bar
     chart: checkbox `Show the goal line`;
   - `ConceptField(label: "Name", note: "optional", placeholder: {tracker
     name} or "Chart", maxLength: 200)`.
7. A save error (alert line, announced): always `That didn’t save. Try
   again.` (plain words, never the thrown message, spec §10.5).

Foot: editing: `Remove` (secondary, → §5.3 remove) and `Save` (primary
full, busy `Saving`); adding: `Cancel` and `Add the chart` (busy `Adding`),
the latter left out when nothing can be charted (item 1). Disabled with no
tracker or a refusal. Save: `draftFields(draft, tracker)`;
an edit that clears the name writes `title: ""` (the tracker's name shows).
`createWidget` or `updateWidget` returning nil keeps the sheet open (the
store toasted). The sheet opens (each time `open`/the widget changes) on
`draftFromWidget(widget, tracker)` when editing, else on
`defaultDraft(first)` where `first` is the first listed tracker with no
`chartRefusal`, else the first listed one.

### 5.7 `ChartPicture` and the calendar (`ChartPicture.jsx`, `Boards.module.css`)

- `line` → `TrendLine(values, min, max, height, label: alt)` with the goal
  line overlaid; `bars` → `MiniBars(values, max, height, label: alt,
  longLabels: labels)` with the goal line; `split` → `HBar(segments)`;
  `heatmap` → `HeatmapView`.
- **Goal line**: a 2 pt dashed line in `l.ink` across the chart at
  `goalTop` percent from the top (`lineGoalTop`: TrendLine pads 10% top and
  bottom; `barGoalTop`), decorative.
- **HeatmapView** (accessibility: one image labelled by `alt`): week
  columns, Monday at the top, 3 pt gaps, cells square with radius 3, the
  grid at most `weeks × 18` pt wide. A cell's step (1 to 4, its value
  against the busiest day, `heatmapColumns`) shades on a ramp that only
  grows stronger: step 1 `l.soft`, 2 `l.mid`, 3 the midpoint of `l.mid`
  and `l.mark`, 4 `l.mark`; no value: `l.soft` at 45% opacity; a future day:
  clear with a 1 pt inner ring of `l.mark` at 25%; today: a 1.5 pt `ink`
  outer ring. Never the solid (it breaks the ramp in dark).

---

## 6. The chart primitives at screen level (`src/ui/charts/*`)

The primitive geometry, tones and Audio Graphs are specified in
`10-design-system.md` §9.8 (it wins on geometry). What the screens in this
file rely on, as read from the code:

| Primitive | Inputs the screens pass | Text alternative when no `label` |
|---|---|---|
| `MiniBars` | `values: [Double?]` (nil or ≤0 = a 4 pt soft stub, never a gap; a bar is at least 8 pt, a pending outline at least 10 pt), `labels` (letters, phone only), `longLabels` (full day names), `todayIndex` (default last), `pending: Bool or Double` (dashed outline on an empty today: a number draws its height in the same units, `true` half height), `max`, `height`, `tone`, `format` | `Monday 6.1, Tuesday nothing, …, Sunday not yet` (`{day} not yet` for a pending today) |
| `MiniLine` | `values` (nil breaks the line), `labels`, `longLabels`, `todayIndex`, `min`/`max` (1…5), `pending` (dashed hollow point today at the baseline or mid-height), `baseline` (dashed reference at the mean), `height` | as MiniBars |
| `DayBoxes` | `days: [.done, .missed, .pending, .future, .todo]`, `columns` (7), `size` (`.sm` 13 radius 4 / `.md` 16 radius 5), `noun` | `{done} of {n} {days|steps} done` + `, today not yet`, where `{n}` = `days.count − future` and the noun is `steps` when any box is `.todo` (else `days`) unless `noun` is passed |
| `Ring` | `value`, `max`, `size` (80/84), `label`, `unit` | `{value} of {max} {unit} today`; centre `5/8` (display 22 at 800, the `/8` 14 in `l.ink`); 8 pt stroke on an 80 unit box, track `l.soft`, arc `l.mark` round-capped from 12 o’clock |
| `TrendLine` | `values`, `min`/`max` (default the data's range; flat = middle), `height` (34 default), `tone` (`tint`, `solid`, `surface`), `format` | `From {first} to {last}`, or `No entries yet` |
| `MonthGrid` | `days`, `startWeekday` (0 = Monday), `done: [Int]`, `today` (day number; nil = a past month; 0 = a future month), `weekdays` letters, `size` (`.md` 30 pt cells radius 9; `.sm` 26 pt radius 8), `monthName` | `{October}: entries on the 2nd, 4th, 7th. Today is the 18th` / `no entries yet` |
| `HBar` | `segments: [(label, value, display)]`, `layout` (`.stacked` default; `.rows` for the time page's categories), `total`, `tone` (`tint` / `surface`) | stacked: `{Fiction} {58}%, …`; rows: real text per row |
| `ProgressBar` | `value`, `max`, tone | decorative on the hero (its figure says it) |

MonthGrid day states (D6): a day with an entry is `l.solid` with
`l.onSolid` text and the solid ring; today with an entry adds a 2 pt
`surface` gap and a 2 pt `ink` ring; today without one is a 2 pt `ink`
inner ring; a past day without one is `sunken` with `dim` text; a future
day has a 1.5 pt `rule` inner outline and `faint` text.

Every chart is one accessibility element (`.accessibilityElement(children:
.ignore)` + label) and MiniBars, MiniLine, TrendLine and HBar attach an
`AXChartDescriptor` (file 10). Build them in SwiftUI `Path`/`Canvas`, not
Swift Charts.

---

## 7. A tracker's page (D6, the DD3 inspector; `Tracker.jsx`, `TrackerBody.jsx`, `TrackerFoot.jsx`, `History.jsx`, `EntryImages.jsx`, `utils/trackerPage.js`)

The place for full control (D-15): the head in its colour with this week's
figure, a workout's newest route (P8.6), its metric tiles (P8.2), a
goal's pace and checkpoints (P9.2, §7.14), the month, where it is asked
and who can see it, the part that fits what it tracks, its history (edit and delete any entry), and at the foot the main
action with a quick pick. A workout of yours also has `Import` in the
head's back row (P8.6, §7.13). A Books or Films tracker (P10, D-31) has
its shelf, or its diary and watchlist (14's `LibraryPartsView`, 14 §6), in
place of the month, the week and the history, and `Add a book` or `Log a
film` at the foot.

### 7.1 Entry and route resolution (`TrackerRouteView`)

Reached from a list row, a tile (phone), the inspector's `Open {name}’s
page`, Home, a feed card, a notification, a deep or universal link
(`/profile/:actor/:nsid/:rkey`, the `/space/…` form), the reconcile toast,
and the App Intents "Open tracker". `TrackerRouteView(uri: String?,
uriStatus: RecordUriState.Status, retryUri:, suffix: .none | .history |
.log, focus: .none | .reconcile)` decides, signed in (signed out it is
§9.4's public page, before the store is ever looked in: signed out the store
never starts):

| Condition | Shows |
|---|---|
| `uri == nil`, status `.resolving` (a handle in the link), or `.ready` before the uri arrives | **Skeleton**: `TrackerSkeleton(back: Trackers)` (§7.10) |
| `uri == nil`, status `.missing` | **Unresolved** (announced): a sub-page titled `Tracker`, back to `Trackers`, `MissingRecordView(why: .gone, title: "No account has that handle", live)`, message `The link may be mistyped, or the handle may have changed.`, with `All trackers` (secondary, small → Trackers) |
| `uri == nil`, status `.offline` | Unresolved: `MissingRecordView(why: .offline, title: "This tracker needs a connection")`, message `It opens once you’re back online.`, no action |
| `uri == nil`, status `.failed` | Unresolved: `MissingRecordView(why: .failed, title: "This tracker didn’t load", onRetry: retryUri)` (`FAILED_LINE`, Try again asks the lookup again) |
| not in the store, not your repo (`isMine`) | `RemoteTrackerView(uri)` (§9) |
| not in the store, yours, and in `store.refused` (02's `wasRefused`) | **Not saved** (announced): `MissingRecordView(why: .refused, title: "This tracker wasn’t saved")`, message `The server refused it, so it isn’t in your account. Make it again.`, with `New tracker` (secondary, small → `openCreate()`); `.refusedCard(uri:active: true)` claims the refusal and takes down the made toast (§1.5). Checked before the reasons below, even while the load is out |
| not in the store, yours, `missingState == .gone` (a whole load came back without it) | **Gone**: `MissingRecordView(why: .gone, title: "This tracker is gone")`, message `It may have been deleted, here or on another device.`, with `All trackers`; announced only when it replaced the skeleton |
| not in the store, yours, `.offline` | **Not on this device** (announced): title `This tracker isn’t on this device yet`, message `It needs a connection to load. It will open once you are back online.`, with `All trackers` |
| not in the store, yours, `.failed` (the load came back failed or partial) | **Didn't load** (announced): title `This tracker didn’t load`, `FAILED_LINE`, Try again (the store's refresh), then `All trackers` |
| not in the store, yours, `.wait` | Skeleton |
| `suffix == .history` | **History page** (below; its list is §7.5's `FullHistoryView`) |
| else | `TrackerPageView` |

Every state but the skeleton is a sub-page titled `Tracker` with the way
back to `Trackers`, its card in the state column. While one of yours isn't
here and `status == .error`, the route registers with `LoadErrorCenter`
(§1.5). Words: the web's `GONE_TITLE`, `GONE_LINE` and `UNRESOLVED`
(`Tracker.jsx`).

**The History page**: navigation title `History`, whose accessibility label
is `History, {name}` (the web's h1 draws `History` and a reader hears
`History, Run`; its tab reads `History, Run · Ethogram`); the way back is
the tracker (its name). Over `FullHistoryView` (§7.5) sits the load line
with `stale: "This history may be out of date."`, shown only once
`status == .ready` (a refresh that failed).

`suffix == .log`: once the tracker is known, open the log sheet
(`OverlayCenter.openLogSheet(trackerUri:)`) one time and replace the route
with the plain page. `focus == .reconcile` (from the "stopped on two
devices" toast, file 11 §2.11): once the reconcile card is drawn (retry for
about a second while sessions load), move VoiceOver focus to its heading and
scroll it into view, once per arrival.

### 7.2 Layout

**Phone (D6)**, top to bottom:

1. **`SolidHero`** in the tracker's label (file 10 §9.6): the back row
   (`‹ Trackers`; on the right the sync words on the solid, file 11 §2.6,
   then, for a workout that isn't archived (a workout in a space too: its
   figures, no route), an `Import` text button (`sm`) labelled `Import
   {runs} from a file` (the sport's plural, 09's `sportOf`, in Swift
   `Workout.sportEntry(of:)` resolved once, C-183; `workouts` for
   a sport the app doesn't know) → `OverlayCenter.openImportSheet(_:)`
   (11's `.import` overlay, §7.13), then an `Edit` text button labelled
   `Edit {name}` → `openTrackerSettings(uri)`; someone else's tracker
   never has Import); the title row (a 44 pt circle with the glyph at 24, the name as
   the `h1`); `Archived` as the description when archived; the figure
   block from `heroModel` (§7.6): label (`This week`), value (`14.1`), unit
   (`of 20 km`), the on-solid progress bar (`SolidHero(progress:)` with
   `progress.mark` when the goal has a pace: 10's `ProgressBar(mark:)`,
   a decorative tick where the plan's line stands), the note (`5.9 km to
   go this week.`; with a pace `9 books to go, on pace for Dec 27.`).
2. **`SolidPanel`** rising 24 pt over the band: first the load line
   (`LoadNoticeView`, §1.5) with `stale: "These figures may be out of
   date."`, computed only once `status == .ready` (so it speaks only after
   a refresh that failed; a failed first load is the app's toast) with
   `total: 1`; then `TrackerBodyView(history: true, conflicts: true)`
   (§7.3). iPad puts the same line first in the panel, above the double
   stops and the foot.
3. **The foot as the page's bottom bar** (when there is a main action, a
   quick pick or a reason): pinned through 10's `.scrollFoot { … }` (10
   §6.5; the web's `ScrollFoot`, no `hint`), a bottom safe-area inset of
   the page's scroll view, `page` background, a hairline on top, padding
   12/16 and bottom max(30, safe area + 12): `TrackerFootView(size: .lg)`
   (D6 "5 km · Log a run"). While the page runs on under it, a 32 pt fade
   of the bar's own `page` background hangs from its top edge (lifted
   while a hardware keyboard is connected; 10 §6.5 measures it); no arrow
   and no indicator flash.
   The tab bar is hidden on this page while the foot shows
   (`.toolbar(.hidden, for: .tabBar)`), as the web hides it
   (`data-tabbar="off"`); a focused control scrolls clear of the bar
   (`scrollPadding`), and toasts sit above it (file 11 §2.10).

Native chrome: keep the system navigation bar for the back button
(`‹ Trackers`) and put `Import` (a workout's), `Edit` and the sync words
in its trailing items,
with `.toolbarBackground(.hidden, for: .navigationBar)` and
`.toolbarColorScheme(.dark)` (`.light` where the label's on-solid is ink:
mustard, and a pale colour of the owner's own, D-37)
so the items read on the solid; the hero then omits its own back row. The
solid extends under the status bar.

**iPad** (no artboard; the build): the hero is a rounded card (radius 30)
at the top of a centred column (max `content-max` + padding); under it, the
panel without overlap: first, for a timer, the double-stop cards
(`TimeConflicts`); then the foot **in flow** (`TrackerFootView(size: .md)`,
max width 560, 16 above and 24 below); then two columns: the body (`flex
999 1 520`) and a rail (300 to 400 pt) holding the history
(`TrackerHistorySection`: none for a project; for a Books or Films tracker
14's `LibraryPartsView(tracker:)` in the history's place, its headings at
the default level 2, 14 §6). The body is drawn with `history: false,
conflicts: false`. The foot in flow is no ScrollFoot and has no fade.

### 7.3 The body (`TrackerBodyView(tracker, compact:, headingLevel:, editable: true, history: true, conflicts: true)`)

In order (sections 24 pt apart; 20 pt in the compact inspector, where
section titles become 14/20 at 700 `dim`, as artboard DD3 draws them, and lose
their 44 pt head):

1. compact only: **`TrackerFigure`** (the inspector's figure, DD3): label
   14/20 at 700 `dim`, the figure 40/44 display 800 with its unit 16 at 700
   in `l.ink`, the `ProgressBar` in the label colour (with `mark:
   progress.mark` where the goal's pace line stands, §7.6), the note 14/20
   at 600 `ink2`.
2. time: **`TimeTopView`** (§8.1): double stops (when `conflicts`), the
   clock running here, or the line about one running elsewhere.
3. game: **`GameTopView`** (§8.4): the match in play.
4. project: **`ProjectStepsView`** (§8.3) instead of the month.
5. a workout, not compact: **its newest route** (`RouteHead`, §7.12), with
   no heading of its own; the inspector draws none (P8.6).
6. **`MetricTilesView`** (§7.11; P8.2), tiles on the page and rows in the
   inspector; nothing for a tracker with no metrics.
7. not a project: **`GoalPlanView`** (§7.14; P9.2), a goal's Pace and
   Checkpoints, compact in the inspector; nothing for a goal with no date
   and no checkpoints.
8. a Books or Films tracker (14's `Library.libraryOf(tracker) != nil`),
   with `history`, not compact and `editable`: 14's **`LibraryPartsView
   (tracker:, headingLevel:)`** (14 §6; P10, D-31): the shelf (`Reading
   now`, `Want to read`, `Finished`, `Didn’t finish`, `On your shelf`) or
   `Want to watch` and the diary by month, read from the other app's
   records each time the page opens (14's `LibraryStore`), with its own
   empty, waiting, failed and offline states (rule 9). 14 draws it and
   owns its words; 12 places it here and in the iPad rail (§7.2).
9. not a project and not a library: **`MonthSection`** (§7.3.1), whose
   meta leaves its total to a tile that prints it (`withoutTotal`, this
   month only).
10. **`AboutRows`** (§7.3.2), then a form's column privacy line.
11. number, not compact, not a library: **This week** figures (§8.6),
    less the rows a tile prints (`yields.weekRows`).
12. time: **`TimePartsView`** (§8.1).
13. dataset, not compact: a workout's **Best** (`WorkoutPartsView`, §8.7;
    P8.5); any other form's **Last session** and **Best** (§8.5), Best less
    a column's line a tile prints.
14. game: **`GamePartsView`** (§8.4).
15. `history`, not a project and not a library: **`HistorySection`**
    (§7.5); a list tracker's non-compact history is its **Journal**
    (§8.2).

No artboard draws items 5 to 8 or the changes to 9, 11, 13 and 15 (spec
§6 "Metrics", "Workouts", "Routes", "Pace toward a goal" and "Books and
films").

The tiles are worked out once per render of the body, only when the
tracker has metrics (`metricsOf(tracker)`, 07): TrackerKit
`TrackerPage.metricTiles(tracker, entries, now:, live:, skip:, wait:,
unavailable:)` (05) with `live` the running clock's `{seconds, category}`
when it runs on this tracker, `skip = (TrackerPage.figureSpec(tracker,
entries, now:, where: .head, running: nil, context: ctx, viewer:) ?? []) +
[TrackerPage.planFigureSpec(tracker, cal:)].compactMap { $0 }` (the web's
`[figureSpec(…, { where: 'head', liveSeconds, ctx }),
planFigureSpec(tracker)]`: `figureSpec` returns `[FigureSpec]?` and
ignores the live seconds, `planFigureSpec` one `FigureSpec?`; a tile that
prints what the head prints, or the goal's figure where Pace or
Checkpoints prints it, is left out: one fact, one place; 05 §2.5.10,
§2.5.14), and, while
`usePrivatePartsHold(tracker, entries)` (08) is `.loading`, `wait` = 08's
`metricReadsPrivate(tracker, _:)` (that tile waits), or while it is
`.unavailable`, `unavailable` = the same (that tile says why); then
`yields = metricYields(tracker, tiles)` (`monthTotal`, `weekRows`). The
view model recomputes when the tracker, its entries, the minute, the
running seconds or category, or the hold change. Vectors (node, metric,
18 Oct 2026 20:20; scratch `v1.mjs`): `--variant metrics` Run → tiles
`This month` `47.6 km` and `Longest day` `10.0 km` (note `All time · at
least 10 km`, bar full), yields `monthTotal: true` (the month meta reads
`7 days`, not `47.6 km · 7 days`); Ride → `This week’s distance` `57.50
km` (`At least 60 km`, bar 0.958), `Longest ride` `44.30 km` (`All
time`), `Speed` `22.5 km/h` (`All time · at least 25 km/h`, bar 0.901),
`Pace` `2:35 /km` (`This month · at most 2:30 /km`, no bar); Reading (time)
→ `Fiction this week` `2h 37m`; `--variant workouts` Running → `Pace this
month` `5:30 /km` and `Longest run` `21.1 km` (`All time`): the week's
distance and the count are the head's, so they are left out; Cycling →
`Speed this month` `26.3 km/h`, `Longest ride` `80.2 km`; Pool swims →
`Pace this month` `1:54 /100 m`, `Longest swim` `2,500 m`. The plan's
skip (node 22, `TZ=Europe/London`; check-goal-pace.mjs group
"planFigureSpec: the goal’s figure where Pace prints it", line 637, now 17
Dec 2026 12:00 UTC): a form of pages with the tiles `Pages in all`,
`Pages this week` and `Books` (a row count) keeps `Pages this week` and
`Books` under a goal of 500 pages in all by 31 Dec (the pages-in-all tile
yields to Pace), `Pages in all` and `Pages this week` under a goal of 10
rows by then, and all three when the goal counts from its start (a
`since` figure no tile prints) or has no plan; a number goal returns no
`planFigureSpec` (nil: the head carries it).

#### 7.3.1 The month (`MonthSection`, `monthModel`, `shiftMonth`)

- `SectionBlock(title: "{October}" + " {2025}" when not this year,
  headingLevel:)`. On the page the meta sits at the head's end with the
  month arrows: `47.6 km · 7 days` (D6 draws "7 runs"; the build says days);
  in the inspector the meta is the section meta (`October · 47.6 km` reads
  as title + meta).
- Month arrows (shown when there is an earlier month with entries, or the
  month is not the current one): bare 44 pt `Previous month` / `Next month`
  (chevrons), inert at the ends (no earlier entry; the current month).
  Native: also a horizontal swipe on the grid (`DragGesture`) and
  `.accessibilityAdjustableAction` on the grid (increment = next month).
- `MonthGrid(days:, startWeekday: Monday-first, done:, today:, weekdays:
  ["M","T","W","T","F","S","S"], size: compact ? .sm : .md, monthName:)` in
  the label's environment. A yes/no's recorded miss does not count as done.
- Month meta words (`monthMeta`): time `{1h 06m} · {n} day(s)` / `Nothing
  yet`; list `{n} {notes|entries|picks}` / `No notes yet` (`No entries
  yet`, `Nothing picked yet`); dataset `{n} session(s)` / `No sessions
  yet`; game `{n} played` / `No matches yet`; number: `Nothing yet`;
  toggle `{n} day(s) done`; rating `Average {3.3} · {n} day(s)`; a count, a
  counted source or a summed goal `{47.6 km} · {n} day(s)`; else `Average
  {71.4 kg} · {n} day(s)`.
- A tracker with nothing ever logged (no entry with a date) prints no month
  meta at all (`""`): the head and the history already say so (one fact,
  one place). A tracker with history but nothing this month still reads its
  empty words. Vectors (node, fixture Run at 18 Oct 2026): no entries →
  `""`; one entry on 2 Sep → `Nothing yet`; the fixture's entries →
  `47.6 km · 7 days`.
- **A tile's total wins** (P8.2): when a metric tile prints this month's
  total (`metricYields(…).monthTotal`), the meta of the **current** month
  drops its total (`monthModel(…, withoutTotal: true)`): `7 days`, `8
  runs`; an earlier month keeps it (node, `--variant metrics` Run and
  `--variant workouts` Running).
- A workout's meta is in its sport's words (05's `monthModel`): `67.4 km ·
  8 runs`, `220 km · 5 rides`, `7,500 m · 4 swims` (metric; imperial
  `41.88 mi · 8 runs`).

#### 7.3.2 About rows (`AboutRows`; D6 "Asked in · Goal · Who can see it")

A `List` (label `About this tracker`) of `ListRow(size: .md)` with a
chevron and a target when `editable`:

| Row | Value | Shown | Opens |
|---|---|---|---|
| `Asked in` | `askedIn(t, checkins).words`: `Evening check-in`, `Evening check-in, paused`, `Evening and Morning`, `{n} check-ins`, `{n} paused check-ins`, `A check-in`, `Not in a check-in` | not for a connected tracker or one in a space (`never`) | the one check-in's setup (`openCheckinSetup(id)`), else the check-ins list |
| `Goal` | `goalRowWords` (05's `TrackerPage.goalRowWords(t, now:, cal:, locale:, viewer:)`, 05 §2.5.1, with the page's `now`, §1.4, no default; the web reads the real clock): `20 km a week`, `No goal`, …; a goal that builds over time ends with its span (04's `goalClause`, §2.10; P9.2): `24 books in all by Dec 31` (check-goal-pace.mjs line 382), `24 books from Jan 1 to Dec 31` (its group at line 469, counting from the start), `12 films from Jul 10 to Oct 8` (`--variant pace`'s Films, §7.14) (§10.4) | not for a project | settings `goal` |
| `Finish by` | `28 Nov · 6 weeks left` / `Not set` | project, when set or editable | settings `input` |
| `Counts` | the source's plain name (`Bluesky posts`, …; `sourceOf(collection).name`) | connected, not a library | settings `connection` |
| `Kept in` (P10, D-31; no artboard) | the library's app, `Bookhive` or `Popfeed` (14's `Library.libraryApp(tracker)`) | a Books or Films tracker, in `Counts`' place | settings `connection` (14's `LibrarySectionView`, §10.9) |
| `Who can see it` | an icon (globe / eye-slash / lock, 16) + `Public` / `Off your profile` / `A private space` | always | settings `sharing` |

In a space, a `PrivacyNote(kind: .space(notEncrypted: SPACE_COPY.notEncrypted))`
under the rows: `Only the space's members can ask for {name}.` followed by
the not-encrypted sentence (D-8 wording, one constant).

A form whose columns aren't all as visible as the tracker (P8.3) adds one
more `PrivacyNote` after that, from 05's `TrackerPageLog.columnPrivacyNote
(tracker)` (`{kind, text}`, nil for every other tracker), with
`SPACE_COPY.notEncrypted` when its kind is `.space`: `RPE is off your
profile but can still be looked up.` (kind off-profile); `Calories is off
your profile but can still be looked up, and Heart rate is kept in your
private space.` (kind space, so the not-encrypted sentence follows) (node,
`--variant private-fields`, Strength and Ride; scratch `v2.mjs`).

### 7.4 The foot (`TrackerFootView`; `mainAction`, `presetWrite`)

A row (8 apart): the quick pick at its natural width, then the main action
`full`. A timer's foot is `TimeFootView` (§8.1) and a game's `GameFootView`
(§8.4), unless archived (then Unarchive). TrackerKit
`TrackerPage.mainAction(tracker, entries, running, ctx:, now:)` →
`(main, quick, reason)`:

| Tracker | Main (`Button(.label)` in the tracker's colour) | Quick pick | Reason (when there is no main or quick) |
|---|---|---|---|
| archived | `Unarchive` → `store.toggleArchive(t)` | none | (`Archived. Unarchive it to log again.`, not shown since main exists) |
| number · Books or Films (P10, D-31; no artboard) | `Add a book` / `Log a film` (14's `LibraryWords.add`) → `OverlayCenter.openLibrarySheet(uri)` (14's sheet, 14 §7, §8) | none | none |
| number, connected (not a library) | none | none | `It logs itself, so there’s nothing to log by hand.` |
| time | `Start` / `Stop` | `Add past` (secondary, label `Add past session for {name}`) | |
| list | `Pick one` (choice) / `Write an entry` (composer) / `Add a note` (note) → log sheet | none | |
| dataset | `Log {name}` → log sheet | `Same again` (label `Same again: {Thursday}’s session` / `Same again: the last session` when the last session has no date) when there is a last session | |
| dataset · workout (P8.5) | `Log a {run}` (the sport's noun) → log sheet | `Same again` (label `Same again: {Saturday}’s {run}` / `Same again: the last {run}`) | |
| game | `Log a match` (only when archived falls through; otherwise GameFoot) | | |
| project | `Mark {next step} done` (`Mark the next step done`) → `store.toggleMilestone(t, id)`; the next is the first undone **manual** step | none | none: with no steps, or every step done or linked, there is no foot (the page's Steps section, with its Add a step field, is the way on) |
| number · rating | `Rate {name}` → log sheet | none | |
| number · toggle | `Log {name}` → log sheet | `Mark done` / `Done` (`Pick`; label `Mark done: {name} today` / `Done: {name} today. Undo`) → `tapToggle`. Its word changes, so it is **not** a toggle button: no `.isToggle`, no `.isSelected`; done today keeps the chosen look (a 2 pt inset `l.ink` ring, the web's `data-done`) | |
| number · counter | `Log {name}` | `+{step}` (label `Add {step} to {name}`) → `stepCounter(t, toStored(step, scale) || 1)` | |
| number · amount (`value`, or a legacy `timer` input) with a preset | `Log {name}` | the first preset **that has a value** (`presets.first { $0.value != nil }`): its label, else `5 km` / `+5 km` (an `add` preset) → `presetWrite`: a summed reach goal (or an `add` preset) adds to today, else sets today; label `Add {5 km} to {name} today` / `Log {5 km} for {name} today` | |
| number · amount without presets | `Log {name}` | none | |

D6 draws the main action as "Log a run"; the build says `Log {name}`
("Log Run"), and the owner decided it stays (2026-10-20, spec §5: a
free-text name doesn't make a verb phrase).

Vectors (node, the fixture at 18 Oct 2026 20:20): Reading's quick →
`{ kind: "sheet", label: "Add past", ariaLabel: "Add past session for
Reading" }`; Strength's → `{ kind: "repeat", label: "Same again",
ariaLabel: "Same again: Thursday’s session" }`; Stretch not done →
`{ label: "Mark done", ariaLabel: "Mark done: Stretch today", pressed:
false }`, done → `{ label: "Done", ariaLabel: "Done: Stretch today. Undo",
pressed: true }`; Kitchen reno → main `Mark Splashback done`; a project
with no steps, or with every step done → `{ main: nil, quick: nil, reason:
"" }`.

The rows are tried in the table's order: archived first, then a library,
then any other connected number tracker, so a Books or Films tracker
keeps a foot while every other connected one shows only the reason.
Vectors (`--variant library`, 18 Oct 2026 20:20 BST, `TZ=Europe/London`;
scratch `12b/lib-fixture.mjs`): Books → `{ main: { kind: "library",
label: "Add a book" }, quick: nil, reason: "" }`; Films → main `Log a
film`; Books archived → `{ main: { kind: "unarchive", label: "Unarchive"
}, quick: nil, reason: "Archived. Unarchive it to log again." }`.

After a preset: toast `Added {5 km} to {name}` / `Logged {5 km} for
{name}` (success, 2.5 s). After `Same again`: `addRow(t, fields:)` for each
of the last session's rows, then toast `Logged the same row again` /
`Logged the same {n} rows again` (success, 2.5 s); a workout's in its
sport's nouns, `Logged the same run again` / `Logged the same {n} runs
again`. The owner's rows are whole (joined with their private parts), and
`addRow` splits each by its columns' visibility; where a private column
can't be written on this device (no personal space: 08's
`privateInputLocks(tracker, writable: store.privatePartSpace() != nil)`),
the rows go through 08's `RowLocks.lockedOnce(rows, locks)` first, so the
locked values stay only in the first row that holds any and the store
keeps them out and says so in one toast, not once a row. Name fallback `Tracker`
in the foot, `This tracker` in the model.

Rendering: a `sheet` quick pick is a secondary `Button`; every other quick
pick is a `Pick(color:, size: .lg/.md)` (the yes/no's done look above, not
`selected:`). With no main and no
quick: the reason as a 14/20 at 600 `dim` line, or nothing. At AX sizes
the row becomes a column (`ViewThatFits`). Haptics: `.impact(.light)` on
a quick pick; the store's own `haptic()` calls for toggle, step and
milestone (file 10 §5.7). On a phone the page places the foot through
`.scrollFoot` (§7.2, 10 §6.5); on iPad and in the inspector it sits in
flow or pinned with no fade.

### 7.5 History (`HistorySection`, `HistoryList`, `FullHistoryView`; `historyItems`, `utils/entryActions.js`)

- Section title: `Recent` (compact inspector, 3 items), `History` (page, 10
  items); a list tracker's page shows its **Journal** instead (§8.2). With
  more entries than shown: the section action `See all` →
  `openTracker(uri, suffix: .history)`.
- **Not for a Books or Films tracker** (P10, D-31): neither the page nor
  the inspector draws History or Recent for it. 14's `LibraryPartsView`
  takes History's place, in the body on a phone (§7.3 item 8) and in the
  rail on iPad (§7.2). Nothing on its page links to `…/history`; opened
  from a link, that route still draws its entries as any number
  tracker's. `…/log` opens the log sheet, which says why it takes nothing
  by hand (11's; `refusalFor`: `Books is kept in Bookhive. Add a book on its
  page.`, `Films is kept in Popfeed. Log a film on its page.`).
- Empty: `Nothing logged yet.` (a list in the inspector: `Nothing picked
  yet.` / `Nothing written yet.`).
- **An item** (`historyItems`, newest first by day then start/created time):
  a 76 pt "when" column (64 in the inspector) with the day words (`Today`,
  `Yesterday`, `Thu 15` this month, `Tue 29 Sep` earlier, `Tue 29 Sep
  2024` another year; 13/18 at 700 `dim`) and the time under it (600
  `faint`; none for number and time entries); then the title (15 at 800),
  the reading (15 at 800: `6.1 km`, `Done`, `Not done`, `Good · 4`, `45m ·
  Fiction · 21:05 to 21:50`, `Squat 5×5 · 80 kg`, `Won · vs Sam · 6 rounds`,
  `In play · 73–73`), the note (15/21 regular `ink2`, keeps line breaks; cut
  at 120 with `…` in the inspector), a flag (`Imported` / `Automatic`, 12 at
  700 `dim`; a workout's `auto` row, one imported from a file, reads
  `Imported`, as a backfilled one does) and the photos (not in the
  inspector; §7.7); then, on the page,
  a `MoreMenu(label: "Change the entry from {day}{, at}")` with `Edit` and
  `Delete`. `at` (`historyItems`' new field) is the `HH:MM` that tells two
  entries of a day apart (`startedAt`, else `createdAt`), empty for a
  number (one entry a day): `Change the entry from Thu 15, 20:41`, `Change
  the entry from Yesterday`. Vectors (node, fixture): Run's first three
  `at` are `""` (`Yesterday`, `Thu 15`, `Sun 11`); Reading `Today` `17:30`
  and `12:35` (its line shows no `time`, the reading carries it); Strength
  `Thu 15` `20:41` and `20:40`, whose `time` equals `at`.
- **A workout's row** (P8.5, P8.6): its reading is one line in the
  sport's figures (05's `historyItems` over 09's `rowFigure`: `10.2 km ·
  52:10 · 5:07 /km`, `55.6 km · 2:03:33 · 27.0 km/h`, `2,200 m · 38:30 ·
  1:45 /100 m`), which breaks only between its parts, never inside one, so
  a pace's `/km` never stands alone (`keepParts`: every space inside a
  part becomes a no-break space, U+00A0, and the parts join with ` · `;
  natively the same string in one `Text`). A row that carries a route (`it.route`, the owner's: a private
  one from its part) draws it small under the line, not in the inspector:
  `RouteFigureView(polyline, label, size: .sm, tone: .surface)` (§7.12),
  4 pt above and 2 below, its start ring holed in the page colour (the
  canvas on iPad: 10's `routeHole` environment `.canvas`, C-192; the
  web's `--route-hole`). Vectors (node, metric,
  `--variant routes` with the personal space read; scratch `v1.mjs`):
  Running's first row `Yesterday` `09:00` `6.1 km · 31:47 · 5:13 /km`
  flag `Imported`, route `Route of the run yesterday, 6.1 km`; `Thu 15`
  `Route of the run on Thursday, 6 km`; `Tue 13` `Route of the run on
  Tuesday, 10.2 km`; Cycling (private routes) `Route of the ride on
  Friday, 55.6 km`, `Route of the ride on Monday, 28 km`, `Route of the
  ride on 9 Oct, 80.2 km` (a date past the week, 04's
  `dates.js#routeDayWords`, never the locale's date),
  and a hand-logged `Tue 6` row with no flag and no route; with `--spaces
  off` the same rows with no route anywhere.
- **A form's private columns** (P8.3): until this device has read the
  owner's private parts (`usePrivatePartsHold`, 08), or where it can't, one
  line under the section head says which columns are kept in your private
  space and why they aren't shown (05's `privateHistoryNote(tracker,
  hold)`): `Heart rate is kept in your private space, which hasn’t loaded
  yet.` / `… which isn’t available here.` (nil once read, or for a form
  with no private column; node, `--variant private-fields` Ride). In
  `History` (the page's section and the inspector's `Recent` alike) it is
  left out while a metric tile that reads a private column (and isn't
  broken) says it already, and when there are no items; the full history
  always draws it over its list (with nothing logged it draws only
  `Nothing logged yet.`).
- `Edit` is offered only when the tracker takes hand logs
  (`refusalFor(t) == ""`: not archived, not connected, not a project) and
  opens the log sheet on that entry (`openLogSheet(trackerUri:, date:,
  rkey: nil for number else entry.rkey, edit: true)`); a game's Edit opens
  `MatchSheet` (§8.4). The whole menu is absent for a connected number
  tracker (its entries follow their source). The edit starts from the
  stored row (02's `entriesByTracker`), never from a row 20's Apple
  Health view drew with heart rate added on this device (C-231).
- `Delete` (`EntryActions.deleteEntry` with the store calls injected):
  number `clearDay(t, date)`, time `deleteTimeEntry`, list
  `deleteListEntry`, dataset `deleteRow`, game `deleteGameSession`. An
  entry with photos asks first (`DeletePhotosSheet`, §8.2) and has no Undo:
  toast `Entry and its photo deleted` / `Entry and its {n} photos deleted`
  (info). `deleteEntry` itself refuses such an entry when no confirm is
  passed (returns false, writes nothing), so no caller can delete photos
  without asking (vectors, node: two photos, no confirm → false, no call;
  confirm answering false → false; answering true → deletes and toasts
  `Entry and its 2 photos deleted`, info). Otherwise toast `Entry deleted`
  (info, 6 s) with `Undo` →
  `store.restoreEntry(t, entry)`. Toast only once the entry is really gone
  (the store refuses some deletes quietly). Afterwards VoiceOver focus goes
  to the menu of the row now in its place, else the one before, else the
  section heading.
- **Full history** (`…/history`): section title `{n} entry` / `{n}
  entries` (a workout's in its sport's nouns, 09's `countWords`: `12
  runs`, `8 rides`, `1 swim`), 50 at a time, then `Show older entries` (secondary sm, +50).
  After `Show older entries` focus moves to the first newly shown row: its
  menu, else the row itself (the web's `focusRow.js#focusRowAt`; the last
  page takes the button away, so focus would otherwise fall to nothing):
  natively an `@AccessibilityFocusState` keyed by entry id, set once the new
  rows are drawn. With no entries at all the page shows only the line
  `Nothing logged yet.` (no `0 entries` section over it; the page's title
  is History). A list tracker's full history is its journal in full (§8.2).
- Native: `.swipeActions(edge: .trailing)` on each history row with
  `Delete` (destructive role, same call and toast) and `Edit`; keep the
  `MoreMenu` for VoiceOver discoverability (or expose both as
  `.accessibilityActions`).
- `editEntry(tracker, entry)` (exported by `History.jsx`, also used by
  Today's sessions on a timer page) is exactly `openLogSheet(trackerUri:
  uri, date: entry.date ?? nil, rkey: substrate == .number ? nil :
  entry.rkey, edit: true)`.

### 7.6 The head (`heroModel`; TrackerKit `TrackerPage.heroModel`)

`(label, value?, unit, progress?, note)`; `value == nil` means nothing to
print yet (never a false 0 for an open tracker).

| Tracker | Label | Value · unit | Progress | Note |
|---|---|---|---|---|
| project | `Steps` | `{done} of {total}` | done / total | `Next: {title}{, due 27 Oct}.` / `Every step is done.`; no steps: `No steps yet.` |
| time, weekly reach goal | `This week` | `{4h 10m}` · `of {5h}` | | `{50m} to go this week.` / `Goal reached this week.` |
| time | `This week` | `{4h 10m}` (incl. the running session) | | `{1h 06m} today.` / `Nothing yet today.` / nothing while it runs |
| list | `This week` | `{n}` · `note(s)` / `entry(ies)` / `pick(s)` | | `Last {note} {today|yesterday|Thursday|12 Oct}.` / `No notes yet.` |
| dataset, weekly streak | `This week` | `{n}` · `of {t} session(s)` | n / t | `{k} session(s) to go this week.` / `Done for this week.` |
| dataset | `This week` | `{n}` · `session(s)` | | `Last session {yesterday}.` / `No sessions yet.` |
| dataset · workout, weekly streak (P8.5) | `This week` | `{n}` · `of {t} {runs}` | n / t | `{k} {runs} to go this week.` / `Done for this week.` |
| dataset · workout, weekly distance reach | `This week` | `{27.5}` · `of {40 km}` | the goal's progress | `{12.5 km} to go this week.` / `Goal reached this week.` |
| dataset · workout | `This week` | the week's distance `{27.5}` · `{km}` (the distance column on), else `{n}` · `{run(s)}` | | with a distance: `{4 runs}.` when any this week, else `Last {run} {yesterday|Oct 10}.`; without: `Last {run} {…}.`; never logged: no value, `No {runs} yet.`; while a private distance waits for the parts: no value, the count's note |
| game | `This week` | `{n}` · `played` | | `{w} win(s) this week.` / `No matches this week.` |
| number, reach | `Today` / `This week` / `This month` (by scope), else `Latest`, `Average`, `Since {Oct 9}` (a total counting from its start, P9.2) or `So far` | `{x}` · `of {target} {unit}` | x / target (not for a decrease), with `mark` where the pace line stands (P9.2) | `{5.9 km} to go{ this week}.` / `Goal reached{ this week}.`; decrease: `At or under {70 kg}.` / `{1.4 kg} to lose.`; latest with nothing: label `Latest`, note `Nothing logged yet.` (`Nothing synced yet.` when connected); with a pace (P9.2): `{9 books to go}, on pace for {Dec 27}.` / `{12 films to go}, {1 films} behind the pace for {Jan 7, 2027}.` / `{3 films to go}, past {Oct 8}.` |
| number, streak | `Streak` | `{n}` · `day(s)` / `week(s)` / `month(s)` | | toggle `Done today.` / `Not done yet today.`; else `{2 km} today.` / `Nothing yet today.` |
| number, limit | `Today` / `This week` / `This month` | `{x}` · `of {target} {unit}` | x / target | `{1} left today.` / `Over by {1} today.`; a zero limit: label `Clean for`, `{n}` · `days`, no note |
| number, range | `Latest` | `{x}` · `{unit}` | | `In your range.` / `Outside your range.`; none: `Nothing logged yet.` |
| number · rating, no goal | `This week` | `{3.3}` · `average` (nil when none) | | `Today: {Good}, {4}.` / `Not rated today.` / `Nothing rated this week.` |
| number · toggle, no goal | `This week` | `{k}` · `of {d} day(s)` | k / d | `Done today.` / `Not done yet today.` |
| number · Books or Films, no goal (P10, D-31; 14's `Library.libraryHero`, 14 §2.7) | `This year` | `{5}` · `books` / `book` (`films` / `film`), this year's count, `0` when none | | `{1} this month.` / `None finished this month.` (`None watched this month.`) / `Nothing finished yet.` (`Nothing watched yet.`) when it has no entry at all |
| number · counter or counted source, no goal | `Today` | `{n}` · `{unit}` (`1 post`) | | `{12 posts} this week.` |
| number · amount, no goal | `Latest` | `{71.4}` · `{kg}` | | `Logged today.` / `Logged {yesterday|Thursday|12 Oct}.`, or with two readings this month `+{0.6 kg} this month.` / `−{0.6 kg} this month.` / `No change this month.`; none: `Nothing logged yet.` / `Nothing synced yet.` |

VoiceOver: the figure block reads as one element, `"{label}, {value}
{unit}. {note}"` (e.g. "This week, 14.1 of 20 km. 5.9 km to go this
week."); the bar is hidden, and its mark with it (the note says the pace).

**A number goal with a pace** (P9.2, D-30; no artboard, spec §6 "Pace
toward a goal"; 05 §2.5.2 `heroModel` over 04's `GoalPace.goalPlan`,
`paceNote` and `paceMark`, 04 §2.21): a reach that builds over time and
has a date or checkpoints keeps its label, value and unit, and its note
becomes the pace: the old note without its full stop, then `, on pace for
{end}.`, `, {behindBy} behind the pace for {end}.` or, past its date, `,
past {end}.` (`{end}` the date the line runs to, with its year when it
isn't this year; 04's `dayText`); met, the note is the head's own, with
no pace. The bar gains
`progress.mark`, the share of the target the plan's line stands at today
(0 to 1), drawn as 10's `ProgressBar(mark:)` (and `SolidHero(progress:)`'s
`mark`); none past the date, once met, coming down, or with no target. A
total that counts from its start (`goal.countFrom == "start"`; never a
latest reading) is labelled `Since {day}` (04's `GoalEngine.countFromDay`:
the plan's `startDate`, else the tracker's `createdAt`), and its value is
only the entries since that day. Only a number tracker's head carries the
goal; a time, list, dataset or game tracker's head stays its week, and its
goal's figure and pace go to Pace (§7.14). Vectors (node 22,
`TZ=Europe/London`, en-US; `--variant pace` at 18 Oct 2026 20:20, scratch
`12a/pace-fixture.mjs`): Books `So far` `15` `of 24 books`, note `9 books
to go, on pace for Dec 27.`, progress `{ value 15, max 24, mark 0.5833 }`
(14 of 24); Films `Since Jul 10` `9` `of 12 films`, note `3 films to go,
past Oct 8.`, progress `{ 9, 12 }` and no mark; Films once started again
`Since Oct 9` `0` `of 12 films`, note `12 films to go, 1 films behind the
pace for Jan 7, 2027.`, mark 0.0833. check-goal-pace.mjs group "the head:
mark and note" (line 286, now 17 Dec 2026 12:00 UTC): Books note `1 books
to go, on pace for Dec 31.`, mark 22/24 (the line's 22.86 as a whole
count); with no date `1 books to go.` and no mark. check-trackers.mjs
(§2.5's group): Films counting from 1 Nov `Since Nov 1` `4` `of 12
films`; counting everything `So far`.

**Books and Films** (P10, D-31; no artboard, spec §6 "Books and films"):
with no goal the head reads the year from the entries the connection
keeps (one a day on the day a book was finished or a film watched, 14
§2.7), never `Today` or `Latest`; with a goal it is the number tracker's
row for that goal above, the pace included. Vectors (node 22;
check-library.mjs group "the head with no goal: this year, this month",
line 325, which pins `TZ=America/Los_Angeles`, now Thu 17 Dec 2026 18:30;
119/119 pass): entries 3 Dec ×1, 10 Dec ×2, 1 Mar ×1 and 31 Dec 2025 ×4
→ `This year` `4` `books`, note `3 this month.`, no progress; Films with
none → `Nothing watched yet.`; one film in March → unit `film`; Books with
only March → `None finished this month.`. `--variant library` (18 Oct 2026
20:20 BST, `TZ=Europe/London`; scratch `12b/lib-fixture.mjs`): Books
`This year` `5` `books` `1 this month.` (6 entries, one from Dec 2025);
Films `This year` `9` `films` `3 this month.`; with no entries `0`
`books` `Nothing finished yet.` (Films `Nothing watched yet.`).

Workout vectors (node, metric, `--variant workouts` at 18 Oct 2026 20:20;
scratch `v1.mjs`, `v6.mjs`): Running `This week` `27.5` `km` `4 runs.`;
Cycling `83.6` `km` `2 rides.`; Pool swims `2,200` `m` `1 swim.`
(imperial Running `17.09` `mi`, Pool swims `2,406` `yd`); Running with a
40 km weekly reach `27.5` `of 40 km` `12.5 km to go this week.` (progress
0.6875); with a weekly streak of 6 `4` `of 6 runs` `2 runs to go this
week.`; with nothing this week `0` `km` `Last run Oct 10.`; with the
distance column off `4` `runs` `Last run yesterday.`; no entries, no value
and `No runs yet.`. A measured number amount's figure prints in the
viewer's system (07's `figures.js`).

### 7.7 Photos on an entry (`EntryImagesView`)

A list labelled `Photo` / `{n} photos` of 88 pt squares (radius 12 =
`--r-segment`, `sunken`, 8 apart, wrapping). Each loads its URL with
`ImageService.resolveImageUrl(did:, image:)` (NET, cached per DID; TrackerKit
`BlobURL`), `AsyncImage` with `.scaledToFill()`; while loading, offline or
failed, the alt text stands in (12/16 regular `dim`, centred, 4 pt inset,
or `A photo`).
The image's accessibility label is its alt text (empty alt → hidden).

### 7.8 States on the page

- **Offline**: everything on the page that writes is OFF; photos need the
  network (alt text stands in); the sync words say `Offline`.
- **A refresh that failed**: the figures shown are this device's copy, and
  the panel's first line says `These figures may be out of date.` with Try
  again (§7.2); the History page says `This history may be out of date.`
- **One of yours that isn't here** (not saved, gone, not on this device,
  didn't load) and **a handle that didn't resolve**: §7.1.
- **Signed out**: §9.4.
- **Archived**: description `Archived`; the foot is `Unarchive`; history
  rows keep `Delete` but lose `Edit`; time sessions lose their menu; steps
  are disabled; the match in play keeps its scorecard read only.
- **Connected (auto-tracked) number**: no foot action (the reason line),
  no history menu, `Counts` row, no `Asked in` row.
- **Books or Films** (P10): the foot's `Add a book` / `Log a film`, the
  shelf or the diary in place of the month, the week and the history
  (each with its own waiting, failed and offline words, 14 §6), `Kept in`
  in `Counts`' place, no `Asked in` row. Offline, the sheet the foot opens
  says it needs a connection (14's); the head and the counts are this
  device's copy.
- **In a space**: `Who can see it` = `A private space` with the
  not-encrypted note; no `Asked in` row. A workout in a space keeps
  `Import` (its figures; never a route).
- **A form's private values not read yet, or not readable here** (P8.3):
  a metric tile reading one waits or says so (§7.11); History says which
  columns are kept in your private space (§7.5); a workout's route waits
  as a block while it loads (§7.12).

### 7.9 Accessibility

- One `h1` (the name). Section titles are headers at `headingLevel` (h2 on
  the page, h3 in the inspector).
- The month grid is one image element with its sentence; the about rows are
  buttons with value; the foot's `Mark done` / `Done` is a plain button
  whose label says what a press does (§7.4), not a toggle.
- Running time is a timer (`.updatesFrequently`) whose label is spoken in
  words (§8.1).
- `Import`'s label starts with its word: `Import {runs} from a file`.
  Metric tiles read as tiles do (10's `Tile`); their bars are hidden. A
  route is one image named `Route of the run on Saturday, 10.2 km`.
- The state cards and the load line are announced when they arrive; a Try
  again replaced by what its retry brought hands VoiceOver focus to the
  title (§1.5).

### 7.10 The page while it loads (`TrackerSkeleton.jsx`)

`TrackerSkeleton(back:, remote: false, label: "Loading the tracker")`: the
page's own shape, so when the tracker lands only its colour and words
change and nothing moves. A `SolidHero` with `color: grey` whose band takes
the skeleton's neutrals (the label solid becomes `sunken`, on-solid `ink`):
the back row, an empty glyph circle, the name as a block half the title's
width and 24 pt tall (VoiceOver reads the h1 as `Tracker` until the name is
known), and, for your own, the figure label as a 72 × 12 pt line and the
value as a 120 × 48 pt block (radius 12). Someone else's (`remote: true`,
§9) has no figure and an eyebrow line (150 × 12 pt) over the name. Under it
the `SolidPanel` holds a `Loading` container labelled `label` with three
`SkeletonRow`s. Used by §7.1 (the skeleton states), §9.2 (loading, and while
the block read is out) and §9.4 (signed out, while the handle resolves).

### 7.11 Metric tiles (`MetricTiles.jsx`; P8.2, D-26)

No artboard: built from 10's `Board`, `Tile`, `ProgressBar` (tint tone),
`List`, `ListRow`, `Skeleton` and `Loading`, as spec §6 "Metrics" says.
`MetricTilesView(tiles:, tracker:, compact: false, hold: nil, busy: false,
onRetry:)` draws the tiles 05's `metricTiles` made (§7.3), which already
leave out a tile repeating the head's figure or the goal's figure where
Pace or Checkpoints prints it (`skip`, with 05's `planFigureSpec`, P9.2);
it converts no figure and invents no word. Read only: no link, no action.

- **Nothing at all** (no wrapper, no space) when there are no tiles or
  `hold == .idle`, so a tracker without metrics is untouched.
- **Page** (`compact: false`): a `Board(label: "Metrics")`, two across on
  a phone and a grid on iPad (10's `Board`), one `Tile` per metric
  (`color` the tracker's, `size .auto`, title the metric's `label`, value
  `figure`, unit `unit`, `valueSize` the tile's, note `note`); a tile with
  `bar` adds `ProgressBar(tone: .tint, value:, max:)` under it (an at-least
  target; decorative, since the figure and the target are printed: hidden
  from VoiceOver). A tile that waits (`hold == .loading`, or the tile's
  `pending`: a private column before the parts are read) is
  `Tile(valuePending: true)` (10's, C-189; never a view passed as the
  value): an 88 pt `Skeleton` at the value line's height (36 at `.xl`, 32
  `.lg`, 28 `.md`, 24 `.sm`; 4 pt above and below) and no unit; its title
  and note stay (the period and the target are the record's). A tile whose private
  column can't be read here has no figure and the note `Kept in your
  private space, which isn’t available here.` (05's tile; 08's
  `PRIVATE_LOCK_WORDS.unavailable`). Node vectors: §7.3; private-fields
  Ride with the parts not read: `Average heart rate` pending with note
  `This week`, or, unavailable, no figure and the note above (scratch
  `v4.mjs`).
- **Inspector** (`compact: true`): a `List(label: "Metrics")` of `ListRow`s,
  title the label, value the `reading` (`5:30 /km`), subtitle the `subNote`
  (`All time · at least 10 km`), no bar; a row with a subtitle is `size
  .auto` and reads as **one run** in a tile's order, `"{label}, {reading},
  {subNote}"` (`This week’s distance, 57.50 km, At least 60 km`), the
  drawn parts hidden; a waiting row's value is a 56×14 `Skeleton`.
- Anything waiting wraps the whole board or list in `Loading(label:
  "Loading the figures")`.
- **A note keeps its unit** (`keepUnit`): the space before a note's last
  word becomes a no-break space (U+00A0), so `at least 25 km/h` never
  leaves `km/h` alone on a line at phone width (`Target 20 km` →
  `Target 20\u{a0}km`; `All time` → `All\u{a0}time`).
- **Someone else's** (§9.3): `hold` is the remote read's status
  (`useRemoteEntries`): `.loading` draws the tiles with every figure
  waiting; `.failed` and `.partial` draw, instead of the tiles, one line
  with the alert icon (18 pt), `These figures didn’t load.` and a text
  `sm` `TryAgainButton` (busy while `busy`, §1.5); `.offline` the offline
  icon and `These figures load once you’re back online.` with no button.
  The line is a polite status filled after it is mounted (the web's
  `useLateWords`), so it is announced when it replaces the tiles.

### 7.12 A workout's route (`RouteHead` in `TrackerBody.jsx`; `screens/shared/RouteFigure.jsx`; P8.6, D-28)

No artboard: spec §6 "Routes", decided by D-28 decisions 2 to 4: an SVG
line in the tracker's colour, a ring at the start and a dot at the end,
**no basemap, no tiles, nothing fetched**.

**`RouteFigureView(polyline:, tracker: nil, color: nil, label:, size:
.md, tone: .surface, align: .center)`** (port of `RouteFigure.jsx`, app
target): decode the stored polyline (09's `WorkoutRoute.decodePolyline`;
a bad string gives no points and draws nothing), and with fewer than two
points draw nothing (the caller then draws nothing in its place); project
it into the size's box (09's `WorkoutRoute.projectRoute`, over the decoded
points or `projectRoute(polyline:…)` from the string: equirectangular,
aspect kept, north up) and hand its `points`, `start`, `end` and
`viewBox` (`width` × `height`, never `box`) to 10's `RouteLine`
(C-188: the projection carries the points its `d` prints, and
`RouteLine` never parses a path). Boxes (the viewBox, near
the box `RouteLine` gives it, so a mark's radius reads close to its
points): `.sm` 64×48 pad 5, `.md` 160×100 pad 7, `.lg` 320×180 pad 10;
`RouteLine`'s heights are 48, 88 and 180 pt and its marks 3, 4 and 5.5.
`align: .end` re-projects into a box exactly as wide as the drawing (the
summary's thumbnail, 11's), at the same scale. The colour is `color` (a
label id), else the tracker's (`colorIdOf`), else the nearest label
environment (a tile's). It is one image element (`.accessibilityElement(
children: .ignore)`, `.accessibilityAddTraits(.isImage)`) named by
`label`, else `Route`. Which route a viewer may see is the caller's (08's
`routeOf` for the owner, `broadcastRoute` for anyone else); this view only
draws what it is given. Natively a `Canvas` or `Path` in the same box; no
MapKit (a map would fetch tiles, which D-28 rules out).

**On the page** (`RouteHead`, a workout, not compact): the newest route,
first under the head with no heading of its own (05's
`latestRoute(tracker, entries, now:)`: the owner's, a private one from its
part), as `RouteFigureView(size: .lg, tone: .surface)` across the body's
width, its start ring holed in the page colour (the canvas on iPad:
`routeHole` `.canvas`, C-192).
While the private parts load (08's `useRouteHold(tracker, entries) ==
.loading`) **and** the tracker has an `auto` row (imports are the only
rows that carry a route), a `Skeleton` 180 pt tall with the card radius
holds its place inside `Loading(label: "Loading the route")` (rule 9);
where the parts can't be read here, or the tracker has no route, nothing
is drawn (settings and the import sheet say why). Vectors (node, metric,
`--variant routes` at 18 Oct 2026 20:20; scratch `v1.mjs`): Running
(public routes) `Route of the run yesterday, 6.1 km`; Cycling (private
routes, the personal space read) `Route of the ride on Friday, 55.6 km`;
Cycling with `--spaces off`: none; `--variant workouts` (routes off):
none.

**Elsewhere in this file:** History's rows (`.sm`, §7.5), the board tile
(`.md`, `.tint`, §4.4) and the import sheet's rows (`.sm`, §7.13). Someone
else's tracker page draws none (§9.3).

### 7.13 Import from a file (`workout/ImportSheet.jsx`, 09's `hooks/useWorkoutImport.js`; P8.6, D-28 decision 4)

No artboard: spec §6 "Routes" ("Import from a file"). Opened by the page's
`Import` (§7.2) through 11's `OverlayCenter.openImportSheet(_:)`
(the `.import` overlay, which needs an account, `OVERLAY_NEEDS_ACCOUNT`);
11's `OverlayHost` draws it as a sheet on a phone and a centred dialog on
iPad, as the log sheet is. Its state is 09's `WorkoutImportViewModel`
(app target, beside this sheet; the port of `useWorkoutImport` over
TrackerKit's `WorkoutImportState`, C-186); this section is the view.
Past workouts from Apple Health don't come in here: they have a list of
their own in the link sheet (26 §1.3), with this sheet's rows (the day and
its line) and its notes (`Already here.`, `Already in {Cycling}.`).

**Not a workout any more.** When the tracker is gone (deleted on another
device), archived since the sheet opened, or not a workout: a sheet titled
`Import` with one line, `This tracker is gone.` / `This tracker is
archived.` / `Only a workout takes files.`, and a `Close` button
(secondary) in the foot. The head's × stays beside it; both close, and
the foot's `Close` carries `.keyboardShortcut(.cancelAction)` (10 §9.7's
foot `Close` rule).

**The sheet.** Title `Import {runs}` (09's `importTitle`: `Import runs`;
`Import workouts` for a sport the app doesn't know), description `GPX or
FIT files, several at once.` (`IMPORT_DESCRIPTION`), leading a `RowIcon`
in the tracker's colour with its glyph at 22. Top to bottom, 16 pt apart
(the log sheet's stack):

1. **Choose files**: a secondary `sm` button with a plus icon, `Choose
   files`, then `Choose more files` once any are read (09's
   `chooseWords`); inert while importing; its accessibility hint is the
   privacy sentence (item 5) when there is one (the web's
   `aria-describedby`). Natively this sheet presents
   `.fileImporter(isPresented:, allowedContentTypes:
   WorkoutFileTypes.allowed, allowsMultipleSelection: true)` (23's
   `Platform/WorkoutFileTypes.swift`: the imported `com.topografix.gpx`
   declaration, then whatever the system resolves for `gpx` and `fit`;
   FIT gets no declaration of its own): the web's `accept` is
   `.gpx,.fit,application/gpx+xml,application/vnd.ant.fit` (09's
   `WorkoutRoute.importAccept`), and the type never decides the format
   (09's sniff reads the bytes). The completion only hands the URLs to the
   view model, which reads each under its security scope into memory and
   releases it (23's `Platform/PickedFiles.swift`, `PickedFiles.read`,
   returning 09's `[WorkoutFileBytes]`) and hands the bytes to 09's
   `WorkoutFileReader.read` (the `routeFiles.readWorkoutFiles` port): 09
   starts at the bytes. The same file may be chosen again. A press while
   `isPresented` is still true means the picker went without saying so: it is
   set anew, or no press would bring another. Both run off
   the main actor in `@concurrent` functions (00 §6.1, C-199; the
   web's Web Worker), and only previews come back: never the full track.
2. **The status** beside it: while reading, visibly, `Reading 1 file` /
   `Reading 3 files` (09's `readingWords`), the sheet's body marked busy
   (`.accessibilityElement` busy; controls inert); after, hidden but
   announced (polite): the found line, then every file problem, as one
   string (`4 runs found. Couldn’t read broken.gpx: …`; just the found
   line when every file read).
3. **The workouts found**: a `CheckboxList` whose legend is 09's
   `foundWords(found, tracker)` (`2 runs found`, `1 run found`; `3 workouts
   found` when any is another sport). One checkbox row per candidate
   (09's `importCandidates`), newest first: label the day (`Today`, `Thu
   15, 07:30` when two share a day), description the row's figure (`10.2
   km · 52:10 · 5:07 /km`) and, when it has one, its note on its own line
   (`This is a ride.`, `Already here.`, `Already in Cycling.`, `Also in
   pauses.gpx.`; 600 `ink2`); a row with a note starts unticked, and one
   already in another tracker can't be ticked; every row is inert while
   importing. With the tracker's routes on (`routesShown`), a row that
   has a route draws it at its end, `RouteFigureView(size: .sm)` (`Route
   of the run today, 10.2 km`), its start ring holed in the list's sunken
   colour (10's `routeHole` `.sunken`, C-192).
4. **Files that couldn't be read**: one line each with an alert icon (16
   pt, 12/16 at 700): 09's file problem lines (`routeParse.fileProblemLine`
   and `workoutImport.workoutProblemLine`; node, scratch `v7.mjs`, `v2.mjs`):
   `Couldn’t read broken.gpx: it isn’t a GPX or FIT file.`, `… it’s damaged
   or incomplete.`, `… it holds no workouts.`, `… it’s too big to read in
   this browser.`, `Couldn’t import a workout in plan.gpx: it has no start
   time.`, `Couldn’t import 2 workouts in rides.fit: they have no distance
   or time.`. Natively the too-big line is never produced: the reader
   never runs on the main thread, so there is no main-thread fallback and
   no size cap (09's C-177, which settles I-77 at its default;
   whether iOS should refuse a very large file at all is 09's
   I-70).
5. **At most one privacy sentence**, 09's `importPrivacyNote(writeState)`
   over 02's `routeWriteState(tracker)`: public → `PrivacyNote(kind:
   .public)` `Routes are public for good once saved. The first and last
   500 m are cut off before saving.` (05's `trackerForm.routePublicWords`,
   in the viewer's units: imperial `The first and last 0.3 mi are cut off
   before saving.`); private → `PrivacyNote(kind: .space, notEncrypted:
   SPACE_COPY.notEncrypted)` `Routes are kept in your private space.`;
   private where the part can't be written → a plain line `Private spaces
   aren’t available here, so no route is saved on this device.`; waiting
   for the personal space → `Waiting for your private space.`; routes off,
   or a tracker in a space → nothing.
6. **An error** (an alert line with its icon): `Nothing was imported. Try
   again.` when the store wrote nothing, or the store's own message.

Foot: `Cancel` (secondary) and the primary in the tracker's colour
(`Button(.label)`, full): `Import 2 runs` / `Import 1 run` (09's
`commitWords`), `Import runs` and inert with nothing ticked; busy
`Importing`; inert while reading or while the private space is still
loading. Import writes the ticked rows through `store.importWorkouts
(tracker, workouts, now:)` (02, offline first, one outbox transaction),
then toasts `Imported 2 runs` (success, 2.5 s; 09's `importedWords`) and
closes. Nothing read from a file outlives the sheet: never the disk, the
snapshot, `UserDefaults`, the outbox, a URL, a toast or a log line (D-28;
C-186). The sheet claims no overlay (the web's busy hold defers a
PWA reload; 11 §2.8's `setOverlayBusy` is a no-op on iOS), and an
account change closes it with every other overlay, its view model and
what it read dropped with it (§1.6).

Accessibility: the title and description are the sheet's; the checkbox
rows are toggles whose label is the day and whose value reads the figure
and the note; the route thumbnail is its own image element after them.
Focus on open goes to the title (nothing takes focus on open, §Conventions).

### 7.14 Pace and Checkpoints (`GoalPlan` in `TrackerBody.jsx`; P9.2, P9.3, D-30)

No artboard: spec §6 "Pace toward a goal" and §7 "Pace words", built from
10's `SectionBlock`, `ConceptList` and `ListRow`; the preview's `--variant
pace` (`detail:Books`, `detail:Sketchbook`, `detail:Films`) is its
picture. `GoalPlanView(tracker:, entries:, now:, headingLevel:, compact:,
partsState:, editable:)` (`Tracker/Screens/Tracker/GoalPlanView.swift`) is §7.3's item 7:
after the metric tiles, on any tracker but a project, on the page and,
compact, in the inspector (§4.6). It reads, and words nothing itself:

- `held = ProjectModel.goalPartsHold(tracker, entries: entries,
  partsState: partsState)` (04 §3.8): while
  a goal on a private column waits for the parts, or can't read them on
  this device, the view draws **nothing** (never a pace from half the
  rows).
- otherwise `sections = TrackerPage.goalPlanSections(tracker, entries,
  now:)` (05 §2.5.14, over 04's `GoalPace`, §2.21): nil (no date and no
  checkpoint, a goal that doesn't build over time, entries not loaded)
  draws **nothing**; else `{ pace?, checkpoints?, restart, addNext }`,
  each section drawn only when it is there. The view model recomputes
  with the tracker, its entries, the minute and the hold.
- Row size `.sm` in the inspector (`compact`), else `.md`.

**Pace** (`pace` present): `SectionBlock(title: "Pace", headingLevel:,
meta: pace.meta (nil when ""), action: paceAction)`; then `pace.line` as a
note when it isn't empty, then `pace.again` as a note when present (both
`.secondary`, 14/20 at 600 `dim`, padding 0 6); then, when `pace.rows` has
any, `ConceptList(label: "The pace toward the goal")` of `ListRow(title:,
value:, size:)` (`At this rate`, `To get there`, `Reached`). `pace.rows`
is `[]` past the date, for a met plan whose `reachedOn` doesn't print
(an entry's malformed day: 04's `paceRows` gives `[]`, C-237), and when Pace holds only `again`; the
section then draws its title and the notes it has (05 §2.5.14 makes a
Pace section only when it has a line, a row or `again`). The meta and
the line carry the goal's figure and its pace where the head doesn't (a
time, list, dataset or game tracker; a number tracker's head says both,
§7.6, so its meta and line are empty).

**Checkpoints** (`checkpoints` present): `SectionBlock(title:
"Checkpoints", headingLevel:, meta: checkpoints.meta (nil when ""),
action: cpAction)` over `ConceptList(label: "Checkpoints toward the
goal")`, one `ListRow(title:, subtitle:, value:)` per checkpoint in the
goal's order: title the name, else the figure with its date (`8 books by
Aug 19`); subtitle, for a named one, the figure with its date (`12 books
by Sep 28`), and then the row is `size: .auto`; value `Reached {when}`,
`Missed`, `Missed by {6 notes}`, `{3 books} to go` / `to lose`, or none
for one not yet next (04's `GoalPace.checkpointRow`).

**The actions**, only where `editable` (your own tracker; §9 passes
false):

- Pace's: `Start again` when `restart` (the date has gone by, or a total
  is met with its date still ahead); else `Add a checkpoint` when
  `addNext` and there is no Checkpoints section; else none.
- Checkpoints': `Add` when `addNext` (not met, fewer than 12, and none
  still ahead: every one reached or gone by).
- `Add` and `Add a checkpoint` are links to the Goal section with one
  checkpoint added: `openTrackerSettings(uri, section: .goal,
  addCheckpoint: true)` (11 §1.2), which puts the one-shot add request in
  `RouteHints.addCheckpoint` as it pushes the section (§10.1, the web's
  `…/edit/goal?add=checkpoint`).
  10's `SectionAction` reads `"{label}, {title}"` (`Add, Checkpoints`).
- `Start again` writes at once (no Save): `goal =
  GoalPace.startAgainGoal(tracker, now: now, cal: cal)` (04 §3.12); when
  it is nil or the same goal, nothing (no write, no toast). Else
  `store.setGoal(tracker, goal)` (02: an
  `updateTracker(tracker, { goal })`, optimistic, through the outbox),
  then `ToastCenter.push("Started again: {goalRowWords(after)}.", tone:
  .info, ttl: 6, action: ToastAction(label: "Undo", perform: {
  store.setGoal(store.tracker(byUri: uri) ?? tracker, before) }))`, where
  `after` is the tracker with the new goal and `before` the goal it
  replaced (the Undo writes over the tracker as the store holds it then,
  the web's `currentTrackerOf`), and the words are 05's
  `TrackerPage.goalRowWords(after, now:, cal:, locale:, viewer:)` (05
  §2.5.1, over 04's `goalClause`). The new goal and the toast's dates both
  read the page's `now`, the same clock the sections were drawn from; the
  web reads the real clock for both (`startAgainGoal(tracker, new
  Date())`, and `goalRowWords`' default), which differs only in the
  minute before a redraw across midnight.
  The plan moves to the new start, so the sections redraw from it; the
  head's label becomes `Since {day}` for a total (`countFrom: "start"`).

Vectors (node 22, `TZ=Europe/London`, en-US):

- `--variant pace` at 18 Oct 2026 20:20 (scratch `12a/pace-fixture.mjs`):
  **Books** (a number total by Dec 27, its head says the pace): Pace with
  no meta and no line, one row `To get there` · `3.9 books a month`;
  Checkpoints `8 books by Aug 19` · `Reached Aug 20`, `Halfway` (subtitle
  `12 books by Sep 28`) · `Reached Sep 21`, `18 books by Nov 17` · `3
  books to go`; no action (a checkpoint is still ahead). **Sketchbook** (a
  journal, off your profile): Pace meta `8 of 40 notes`, line `4 notes
  behind the pace for Nov 27.`, rows `At this rate` · `18 notes by Nov
  27`, `To get there` · `5.5 notes a week`; Checkpoints `10 notes by Oct
  3` · `Missed by 6 notes`, `Half the book` (subtitle `20 notes by Oct
  28`) · `12 notes to go`; no action. **Films** (counting from 10 Jul, its
  date 8 Oct gone by): Pace with no rows and the note `Started again, it
  would run from Oct 9 to Jan 7, 2027.`, action `Start again`;
  Checkpoints `6 films by Aug 24` · `Reached Sep 3`, no Add; Start again's
  toast `Started again: 12 films from Oct 9 to Jan 7, 2027.`, after which
  Pace reads `At this rate` · `0 films by Jan 7, 2027`, `To get there` ·
  `1 films a week`, and Checkpoints `6 films by Nov 23` · `6 films to go`.
- check-goal-pace.mjs, now 17 Dec 2026 12:00 UTC (scratch
  `12a/plan-sections.mjs` re-runs them): group "the head: mark and note"
  (line 286), Books on the way: Pace `{ meta: "", line: "", rows: [To get
  there · 1 books in 15 days] }`; group "Start again and Add a
  checkpoint: when the page offers them" (line 570): on the way with every
  checkpoint reached, Checkpoints' `Add` (`10 books by Jun 30` · `Reached
  Apr 10`, `Almost there` (subtitle `20 books`) · `Reached Sep 10`); with
  no checkpoints, Pace's `Add a checkpoint`; a total met with its date
  ahead, `Start again` and Pace's rows `Reached` · `Dec 14` with the note
  `Started again, it would run from Dec 17 to Dec 16, 2027.`; past its
  date (5 Jan 2027), `Start again` and `Started again, it would run from
  Jan 1 to Dec 31.`; a checkpoint still ahead, neither; 12 checkpoints, no
  Add (11, Add); a reading met (`Reached` · `Dec 15`), neither; met with no
  date, neither; an undated goal whose only checkpoint has gone by and was
  reached, no Pace and Checkpoints' `Add`; group "Start again: the goal it
  writes and the words beside it" (line 791): Films gone by on 7 Dec, Pace
  `{ rows: [], again: "Started again, it would run from Dec 8 to Mar 7,
  2027." }`, no Checkpoints, `Start again`, the toast `Started again: 12
  films from Dec 8 to Mar 7, 2027.`.

Accessibility: each section's heading is a header at `headingLevel`; each
list is one container with its label; a row reads `"{title}, {subtitle},
{value}"`. Start again's toast is announced (11 §2.10) and its Undo is
reachable as the toast's action. No colour says on pace or behind (status
is never a colour); the words do.

---

## 8. The substrates' page parts

### 8.1 Time (`time/TimeParts.jsx`, `TimeFoot.jsx`, `ReconcileCard.jsx`; `utils/timeTracking.js`, `useTimeCategoryFit`)

**`TimeTopView`** (under the head):

1. **Double stops** (`liveConflicts(store.timerConflicts, uri, entries)`,
   re-read from the live sessions): one `ReconcileCard` each (on iPad they
   are drawn above the foot instead, `TimeConflicts`):
   - `ConceptCard(title: "Stopped on two devices", pad: .lg / .md
     compact)`, marked so the reconcile arrival can find it.
   - Text (15/21): `The session that started at {20:00} was stopped on two
     devices. Keep the stop that's right; the other goes.` (more than two:
     `… on {n} devices. Keep the stop that's right; the other ones go.`;
     `the same time` when the start is unknown).
   - A radio `ChoiceGroup` (legend hidden: `Which stop is right for the
     {20:00} session?`), one `ChoiceCard` per stop: title `Stopped at
     {21:06}` (`… an unknown time`), description `{1h 06m}`.
   - `Keep this stop` (secondary, disabled until a choice, busy `Keeping
     it`): `store.resolveTimerConflict(uri, dropFor(keep), keep:)`; a pick
     whose session has gone is cleared; success toast `Kept the stop at
     {21:06}` (success, 3 s); focus moves to what is left of the section.
2. **Running here** (the clock is on this tracker): `SectionBlock(title:
   "Running now", meta: "Since {19:58}")` (no meta in the inspector) over a
   `l.tint` card (radius 24 = `--r-card`, text `l.inkDeep`, padding
   16/16/16/20; 12/16 in the inspector): a 12 pt `l.solid` dot that pulses
   (opacity 1 → 0.35 → 1, 2 s ease-in-out, repeating; still under Reduce
   Motion), the elapsed (display
   40/44, 28/32 in the inspector; `0:42`, `1:06:12` via `formatElapsed`),
   and a line (14/20 at 700): `{category}` or `No category`, plus ` · since
   {19:58}` in the inspector and ` · only on this device` for a clock that
   cannot sync (a space tracker's local clock, `isLocalClock`). The page
   (not the inspector) has `Discard` (text sm, close icon, label `Discard
   the running {name} session`, busy `Discarding`): `store.cancelClock()`,
   toast `Discarded the {42m} session` (info, 6 s) with `Undo` →
   `store.restoreClock(kept)`; focus moves to the foot's Start.
   Accessibility: the elapsed is one element with `.updatesFrequently`,
   label `{name}, running for {1 hour 6 minutes}` (`under a minute`; hours
   and minutes in words) and no live announcement each second.
3. **Running elsewhere** (another known tracker, this one not archived):
   a line (14/20): `{Other}` (a link to it) + ` is running ({1h 06m}).
   Starting {name} stops it and logs it.` (`this one` when nameless).

**`TimePartsView`** (after the rows):

- `This week by category` (when any): `HBar(layout: .rows, tone: .surface)`
  of `weekByCategory(entries, now, running:)` (most first; `No category`
  for none; the running session counted live in its category): each row
  name, bar, `{1h 20m}`.
- `Today` (not in the inspector), meta the day's total `{1h 06m}`: a
  `List` labelled `Today's sessions` of rows (`todaySessions`): title
  `{17:30} to {18:07}`, subtitle `{Fiction} · {note}`, value `{37m}`, and
  (not archived) a `MoreMenu(label: "Change the {17:30} session")` with
  `Edit` (log sheet on that session) and `Delete` (toast `Entry deleted`,
  Undo). Empty: `No sessions yet today.`

**`TimeFootView`** (the page's foot, D6 thumb row; the inspector's foot):

1. With categories: the category control, labelled `Category for the next
   {name} session` (or, while this tracker's clock runs, `Category of the
   running {name} session`). Options (`categoryChoices`): the tracker's
   categories in order (a category the running session still carries but
   the tracker no longer has comes first), then `No category`. The value:
   the running session's category (changing it calls
   `store.setClockCategory(v ?? nil)` at once), else the next session's
   (`startCategory`: picked, else the last session's, else the first).
   Shown as a `Segmented(kind: .radio)` while at most four choices each
   fit one line (`segmentsFit`), else `SelectMenu(look: .outline, lead:
   "Category")`. Native: `ViewThatFits(in: .horizontal)` with the
   segmented first, plus the four-choice cap (TrackerKit `segmentsFit`
   keeps the rule testable; measure with the display font at 16 phone / 15
   iPad).
2. A row: `Add past` (secondary, label `Add past session for {name}`) →
   the log sheet's session form; then `Start` / `Stop` (`Button(.label)`
   full, play / stop icon, busy `Starting` / `Stopping`, label `Start
   {name}, {category}` / `Stop {name}`). Start writes the device's last
   clock (`ArmedClock.writeLastClock(did, uri)`) and calls
   `ClockActions.start(t, category: next)`; Stop calls `ClockActions.stop()`
   (§1.4 toasts). Haptic `.impact(.medium)` on start and stop.

Native additions: Start begins a **Live Activity** for the running clock
(the Dynamic Island elapsed time, a Stop button via an App Intent) and the
widget's Control Center control; both read the same `runningTimer` (see
the App Intents port file). Not required for parity.

### 8.2 List: the journal (`journal/Journal.jsx`, `PhotoViewer.jsx`, `DeletePhotosSheet.jsx`; `utils/journal.js`, `useJournalPhotos.usePhotoUrl`)

On a list tracker's page the History section is the **Journal**:

- `SectionBlock(title: "Journal", meta: "{n} notes")` (`{n} entries`,
  `{n} picks`); on `…/history` the count is the title and the page holds 50.
- Entries newest first, grouped by day (`journalDays`, 25 at a time):
  each day a heading (h3) `Today`, `Yesterday`, or the weekday and date in
  the user's locale (`Thursday 15 October`, plus the year when not this
  year) over its list. A day is not a labelled region of its own (no
  container label per day: a landmark per day would crowd the rotor's
  landmarks); its heading leads it (spec §8).
- An entry: a head row with the time (`20:43`, 13 at 700 `dim`), the
  picked word as a `Chip(size: .sm)` in the tracker's colour (choice
  lists), and a `MoreMenu` labelled `Change {entry}` (or `More for
  {entry}` when it can only be deleted) with `Edit` and, separated,
  `Delete`; then the title (h4, 16 at 800), the words (15/21, keeps line
  breaks), the photos (square, three across in at most 420 pt; a single
  photo takes two thirds of the row), each a button
  labelled `Open {photo|photo 2 of 3} in {entry}: {alt}` (no alt: `{Photo 2
  of 3}, no description`) showing its alt text until it loads.
  `{entry}` (`entryName`): `“{title}” from {today|Tuesday 13 October},
  {20:47}`, or `“{choice}” from …`, or `the entry from …`.
- `Edit`: only when the tracker takes hand logs (not archived); opens the
  log sheet's journal composer on that entry (`openLogSheet(trackerUri:,
  date:, rkey:, edit: true)`). `Delete`: allowed even when archived.
- Delete without photos: `deleteEntry` → toast `Entry deleted` with
  `Undo`. Delete with photos → **`DeletePhotosSheet`**: title `Delete
  “{title}”?` / `Delete this entry?`, text `Its photo goes with it. This
  can’t be undone.` / `Its {n} photos go with it. This can’t be undone.`,
  foot `Cancel` and `Delete the entry` (primary full, busy `Deleting`) →
  `store.deleteListEntry(t, entry)`, toast `Entry and its {n} photos
  deleted`. Focus then moves to the entry now in that place, else the one
  before, else the section heading.
- Empty: `Nothing written in {name} yet.` (`Nothing picked in {name}
  yet.` for a choice list; `this tracker` when nameless).
- More: `Show older notes` (`entries`, `picks`), secondary sm, +25; after
  it focus moves to the first older entry's menu, else the entry (as §7.5's
  `Show older entries`).

**`PhotoViewerSheet`** (a photo up close; a large sheet on phone, centred
dialog on iPad):

- Title `Photo` or `Photo {i} of {n}`; description which entry: `{day
  heading}, {20:43}`.
- The photo as large as the sheet allows (`scaledToFit`), its
  accessibility label the alt text (`A photo with no description` when
  none); while loading: a note icon and `Loading the photo…`; failed: `This
  photo can’t be shown right now.` The caption under it is the alt text or
  `No description` (hidden from VoiceOver, which already heard it).
- Foot: with several photos `Previous` (chevron left) and `Next` (chevron
  right, full), each inert at its end; with one, `Close` (secondary full),
  with the head's × kept beside it and `.keyboardShortcut(.cancelAction)`
  on the foot's `Close` (10 §9.7's foot `Close` rule; with several
  photos the × carries it).
  Hardware ← / → step; each step announces `{Photo 2 of 3}: {alt or "no
  description"}` (polite).
- Native: page between photos with a `TabView(selection:)` styled
  `.tabViewStyle(.page(indexDisplayMode: .never))` (the style is a
  modifier, not a `TabView` initialiser argument), pinch to zoom inside
  each page; keep Previous/Next for VoiceOver and add
  `.accessibilityAdjustableAction` on the photo.

The journal composer itself (title, words, picked word, photos with alt
text, upload) is the log sheet's (file 11 §8.3); `useJournalPhotos` and
`useImageDrafts` belong there. Their rules for this slice: at most four
photos per entry (kept plus new); new photos need a connection (`Images
need a connection. Remove them or reconnect.`); more than the room left
toasts `Up to 4 images {an entry|a row}.`; a tracker in a space takes no
photos: `Photos can’t go in a private space yet.`

### 8.3 Project: the steps (`project/ProjectSteps.jsx`, `LinkStepSheet.jsx`; `useProjectSteps`, `utils/projectSteps.js`, `utils/project.js`)

`SectionBlock(title: "Steps", action: "Edit steps" / "Done")` (the action
only when there are steps and you can change them: editable, not archived,
not the inspector). The count is the head's (`6 of 12`), so the section
repeats no count.

- No steps: when you can change them, no line at all (the head already
  says `No steps yet.` and the Add a step field below is the way on: one
  fact, one place); when you can't, `No steps yet.`
- **The checklist** (`stepsModel`): a checkbox list (legend `Steps`,
  hidden), one row per step in order: label the title (`A step`), the line
  under it (`stepNote`), checked when done:
  - a manual step toggles with `store.toggleMilestone(t, id)` (haptic);
  - a **linked** step is read only, not disabled: it stays focusable, a tap
    does nothing, and VoiceOver hears `Ticks itself when {Run}'s goal is
    met.` (`that tracker` when gone) as a hint; it never carries `done`
    (derived);
  - a broken link (tracker gone or goalless) shows `Relink` (text sm,
    label `Relink {title}`) → `LinkStepSheet`.
  - Disabled (greyed) only when not editable or archived.
  - Step lines: `Linked to {Run} · {14.1 of 20 km}`; `Done · linked to
    {Meditate} · {13-day streak}`; `Linked, but that tracker is gone`;
    `Linked, still loading`; `Linked, but that tracker has no goal`;
    `Done {15 Oct}`; `Due {27 Oct}`.
  - A linked step whose tracker's goal reads a private column (P8.3) waits
    for the parts: every reader of a project (this page, its head, its foot,
    its row on Trackers and its tile on the board) builds its context with
    `partsState: store.partsState` (02's `usePartsState`), and
    `resolveMilestones` (04's `project.js`, `ProjectModel`, 04 §3.8, over
    its `ProjectModel.goalPartsHold(_:entries:partsState:)`, which asks
    08's `privatePartsHold`) judges the goal on no entries while they are
    held, so the step is never ticked or counted from the public values
    alone. While
    loading it carries `held: .loading` and reads `Linked, still loading`;
    where they can't be read, `held: .unavailable` and `Linked to
    {Weigh-in}, kept in your private space, which isn’t available here`.
    Vectors (scratch `v10.mjs`, `stepsModel` with a private-column reach
    goal): `{read: false, reachable: true}` → state `linked`, `held:
    loading`, `Linked, still loading`; `{read: false, reachable: false}` →
    `held: unavailable`, the line above; `{read: true, reachable: true}` →
    no `held`, the goal's own line. The pace line is left out while a step is
    indeterminate (`paceLine` passes the same `partsState`).
- **Pace** (`paceLine`, needs a start and a finish date): `On pace for {28
  Nov}.` / `Behind the pace for {28 Nov}.` / `Past {28 Nov}, with steps to
  go.`
- **Add a step** (can change, fewer than 100): `ConceptField(label: "Add a
  step", placeholder: "Next step", maxLength: 200)` with a trailing `+ Add`
  text button (inert while blank); Return adds; a blank add shows `Name the
  step first.`; after adding the field clears and keeps focus. Then, when
  some tracker has a goal (`linkCandidates`), `Add a step linked to a
  tracker` (outline sm, plug icon) → `LinkStepSheet(adding: true)`. At 100:
  `That's 100 steps, the most a project holds.`
- **Edit steps** (in place): an ordered list labelled `Steps, in order`;
  each row a field `Step {i}` (hint = its line) that saves on Return or on
  leaving the field (a blank rename reverts; Esc reverts unsaved text), and a
  `MoreMenu(label: "More for {name}")`: `Link to a tracker` (or `Change the
  link`), `Unlink it` (linked), separated `Remove`. `{name}` is the title or
  `Step {i}`. Remove → `store.removeMilestone` then toast `Removed {title}`
  (`the step`) (info, 6 s) with `Undo` (puts it back at its index via
  `updateTracker(milestones:)`); focus moves to the field now in its place.
- **Change the order** (`OrderButton`, outline sm, under the fields from two
  steps on) turns them into an `OrderList` (`Screens/Shared/OrderList.swift`;
  the web's `shared/OrderList.jsx`), labelled the same: each step its name
  and its line, 64 tall, with the check-ins' round `MoveButtons` (at an end
  one stays in reach and does nothing), and no other control; on iPad in a
  `listCard()`, since the fill hardly shows on the canvas. A row held
  drags to any slot (`.reorderable()`, `RowOrder.slot`); VoiceOver hears `{i}
  of {n}` as the row's value, has Move up and Move down on it as actions, and
  is told `{name} moved to {i} of {n}.` over the button's own words. Each move
  is written at once (`moveMilestone(t, id, to:)`). Meanwhile the button says
  `Done` (primary sm) and is the way out: the section's own `Done`, Add a step and the
  note at 100 are away (a name typed there and not added is kept). The two lists
  fade one into the other.
- Writes (`ProjectStepsModel`, port of `useProjectSteps`): each reads the
  project's **current** record (`store.tracker(byUri: uri)`) so quick edits
  never undo each other; titles are clamped to 200 graphemes and 400 UTF-8
  bytes (`clampStepTitle`); `addMilestone`, `addLinkedMilestone(t,
  trackerUri:, title:)` (a blank title becomes `linkedTitle(candidate)`,
  e.g. `Run 20 km a week`, else `Linked step`), `renameMilestone`,
  `moveMilestone(t, id, to: slot)`, `relinkMilestone(t, id, uri or "")`,
  `removeMilestone`. A linked step's toggle is refused by the store with
  the toast `This milestone completes automatically from its linked
  tracker.`

**`LinkStepSheet`**:

- Title `Add a step linked to a tracker` (adding) / `Link “{title}” to a
  tracker` / `Link this step to a tracker`; description `It ticks itself
  when that tracker's goal is met.`
- No candidates: `EmptyState(title: "No tracker has a goal yet", message:
  "Give a tracker a goal, like 20 km a week, then link a step to it.",
  headingLevel: 3)`.
- A radio `ChoiceGroup` (legend hidden, `Trackers with a goal`): each
  candidate (your trackers with an active goal, not archived, not a
  project, kept where the project is kept, by name) as a `ChoiceCard` with
  its colour and glyph, title the name, description its goal (`20 km a
  week`); plus `Not linked` / `A step you tick yourself` when the step is
  linked now (not when adding).
- Foot: `Cancel`, and (with choices) `Add the step` / `Link it` / `Unlink
  it`, disabled until the pick changes.

### 8.4 Game: the match (`game/*`; `useGameMatch`, `useCricketTurn`, `utils/game.js`, `utils/gameScorecard.js`, `utils/cricket.js`)

**`GameTopView`** (the match in play, `liveMatchRkey`):

- Page: `SectionBlock(title: "Match in play", meta: "{vs Sam|Against
  someone|Solo} · since {19:40}")` with `MoreMenu(label: "More for this
  match")` (not archived): `Change who you're playing` (versus only) →
  `WhoSheet(title: "Change who you're playing", submit: "Save", busy:
  "Saving")` → `store.setGameOpponent`; and `Discard the match` (destructive,
  separated) → `store.deleteGameSession`, toast `Match discarded` (info, 6 s)
  with `Undo` → `restoreEntry`; focus moves to `Start a match`. Then the
  `ScorecardView`.
- Inspector: the section with one line `{vs Sam} · {112 to 98} · since
  {19:40}`.
- Keep the screen awake while the match is on screen (page, not archived):
  `UIApplication.shared.isIdleTimerDisabled = true` on appear, restored on
  disappear and when the app backgrounds.

**`ScorecardView`** (the match in play, and a finished match in `MatchSheet`):

1. **Totals**: `You` and the total (`0` when none), and against someone
   the opponent's name (`Them` when unnamed) and theirs (display figures
   in the label's environment); cricket adds `{n} of 7 closed` per side.
2. Cricket only (editable): **`CricketBoardView`**, then the rounds.
3. **Rounds** (`roundRows`): a table (caption `Rounds so far` / `Turns so
   far`): columns `Round` (`Turn`), `You`, `{opponent}`, and a hidden
   `Change`; each row its number, each side's words (`sideWords`: `{12}` for
   a single field with its unit, `{Label} {12} · {Label} {3}` for several;
   a toggle reads its label; cricket `20 ×2 · Bull ×1`), empty cells say
   `Nothing` to VoiceOver; a `MoreMenu(label: "Change {round|turn} {n}")`
   with `Edit` (not cricket) and `Delete`. Delete → `deleteGameRound`,
   toast `Round {n} deleted` (info, 6 s) with `Undo` (replays
   `restoreRoundOps`); focus to the next row's menu, else the form.
   Native: a `Grid` with one accessibility element per row: `Round 3. You
   12. Sam 9.` The table sits in a horizontal `ScrollView` (the web's
   `.tableWrap`, `overflow-x: auto`) with 10's `.scrollEdges(.horizontal)`
   (10 §6.5; web `useScrollEdges('x')`): on a narrow screen each side
   fades 24 pt while more columns are hidden there, lifted while a
   hardware keyboard is connected.
4. Points game (editable): **`RoundForm`**: one fieldset per side (`You`,
   the opponent; the legend hidden when solo), a control per round field:
   toggle → checkbox with its label; choice → `SelectMenu` with `Pick
   one` first; number/duration/rating → a numeric `ConceptField` with its
   unit (`.keyboardType(.decimalPad)`; on an iPad `.numbersAndPunctuation`,
   as every number field); text → a text field (max 300). With
   one field per side the field labels hide (the legend names the side).
   Errors after a try: `A number, like 12 or 7.5` on the bad field (`like 12
   or 7,5` where the reader writes it so; `RoundFormState.notANumber(locale)`);
   nothing typed: `Type a score first.` (alert line). Submit `+ Add round
   {n}` (secondary, busy `Saving`) → `addGameRound`; on success the form
   clears and focus returns to its first field. No round fields: `This game
   has no score columns yet. Add one in its settings.`
5. **`RoundSheet`** (Edit a round): title `Round {i}`, the form prefilled,
   foot `Cancel` and `Save the round` (label colour, busy `Saving`) →
   `editGameRound`.

**`CricketBoardView`** (darts cricket, `entryMode == "cricket"`):

- `Segmented(kind: .radio, label: "Who is throwing")`: `You throw`,
  `{Them} throws`.
- The grid (caption: `Marks on 20 down to 15 and the bull. Press a number
  to add a mark this turn.`), in a horizontal `ScrollView` with
  `.scrollEdges(.horizontal)` as the rounds table: rows 20, 19, 18, 17,
  16, 15, `Bull`; columns
  your marks, the target button, theirs. Marks glyph: one slash, an X, a
  circled X (closed); each mark cell says `No marks`, `1 mark`, `2 marks`,
  `Closed` to VoiceOver. A target button (label `{20}: a mark for
  {you|Sam}{, 2 this turn}{, closed by both}`) adds a pending mark for the
  thrower (shows `+2`); a target closed by both is dimmed; nothing is added
  while a write runs.
- Status line (announced): `This turn: {20 ×2 and Bull ×1}`, or when
  decided `Everything is closed with the lead. End the match when you are
  ready.`, else `Press the numbers {you|Sam} hit, then score the turn.`
- `Score the turn` (secondary, inert with nothing pending, busy `Saving`)
  → `addGameRound(t, session, mine ? {fields} : {fields: [], oppFields})`,
  then the turn clears and the darts change hands; `Clear` (text) drops
  the pending marks. The turn resets when the match changes.
- Haptic `.selection` on each mark.

**`GamePartsView`** (after the rows):

- `Record` (`recordRows` over finished matches): `Played {n}`; `Won, lost`
  (or `Won, lost, drew`) `{3–1}` (`{3–1–1}`); `Won {75}%`; `Best {112
  points}` (`Best (lowest)` when low wins). None finished (page): `No
  finished matches yet. Start one, or log one you played.`
- `Head to head` (page): `vs {Ada}` with subtitle `{n} match(es)` and value
  `{1–1}`, most played first.

**`GameFootView`**:

- No match in play: `Log a past one` (secondary, label `Log a past one: a
  match of {name}`) → the log sheet's match form; `Start a match` (label
  colour, full, busy `Starting`): solo starts at once; against someone it
  first drops a pending discard Undo and opens **`WhoSheet`**.
- In play: when you pick results (`resultMode == "manual"`), `End the
  match` opens **`EndSheet`**; otherwise the button names its end
  (`endButton`): `End as a win` / `End as a loss` / `End as a draw` (scores
  decide), else `End the match`. End → `store.endGameSession(t, session,
  result:)`, toast `{Won|Lost|Drew} {112 to 98} against {Sam}` or `Match
  over, {72}` or `Match over` (success, 3.5 s); focus to `Start a match`.
  After a start, focus moves to the first round field (or the cricket
  thrower control).
- A polite status: `A match against {Sam} is in play.` / `A match is in
  play.`

**`WhoSheet`**: title `Start a match`; `ConceptField(label: "Who are you
playing?", note: "optional", max 64, placeholder: the last opponent or "A
name")` (the web focuses it on open only off touch; on iOS it never takes
focus on open and VoiceOver lands on the title), Return submits; `Played before` with up to four recent opponents as
a `PickGroup`; the privacy line (`privacyFor(t, "match")`): `{name} is
public, so this match will be too.` / `{name} is off your profile, so this
match is too. It can still be looked up.` / `{name} is in a private space,
so only its members can ask for this match.` (+ the not-encrypted
sentence); foot `Cancel` and `Start` (label colour, busy `Starting`).

**`EndSheet`**: title `How did it end?`, description `{112 to 98} against
{Sam}`; a radio `ChoiceGroup` (legend `The result`, hidden): `Won`, `Lost`,
`Drew`; foot `Cancel` and `End the match` (disabled until picked, busy
`Ending`).

**`MatchSheet`** (History's Edit on a match): title `{vs Sam}, {Saturday 17
October}`; the scorecard (rounds edit and delete at once); against someone
`ConceptField(label: "Against", note: "optional", max 64)`; a finished match
whose result can be picked: `ChipRadioGroup(legend: "The result")` `Won` /
`Lost` / `Drew`, and with manual results the note `Changing a round leaves
the result as you picked it.`; the privacy line (against someone). Foot
`Close` and, when there is anything to save, `Save changes` (disabled until
changed, busy `Saving`): `setGameOpponent` then `setGameResult` (a
correction: keeps the end and the day, never shares). The head's × stays
beside the foot's `Close`; both close, and the foot's carries
`.keyboardShortcut(.cancelAction)` (10 §9.7's foot `Close` rule).

`GameMatchModel` (port of `useGameMatch`): serialises writes (`busy`; a
second write while one runs returns `{ok: false}`); holds one discard Undo
per tracker (dropped when a match starts or the start sheet opens).

### 8.5 Dataset (`TrackerBody.jsx#DatasetParts`; `utils/dataset.js`)

Page only (not the inspector), when there is a last session:

- `Last session` (meta its short date, `17 Oct`): a list labelled `The last
  session's rows`, each row `rowWords` (`Squat 5×5 · 80 kg`; `A row` when
  empty).
- `Best` (list `Best so far`): `bestByName` (`Squat 85 kg (28 Aug)`, the
  best three named rows on the first measured field with a unit), else
  `bestPerField` (`Weight 120 kg`).
- At web `ddecb23` the lines come from 05's `TrackerPage.formBests(tracker,
  entries, tiles)`: `bestByName` as before; else `bestPerField` **less**
  the line of any column a shown metric tile already prints (a tile whose
  metric reads that column's all-time max: one fact, one place); the
  section goes when nothing is left; a workout never draws this section
  (§8.7). Each `ListRow(size: .sm, title: line)`. Measured columns read in
  the viewer's units (07). Vectors (node, metric, `--variant metrics`;
  scratch `v1.mjs`, `v8.mjs`): Strength `Deadlift 107.5 kg (Oct 3)`, `Squat
  80 kg (Oct 15)`, `Row 57.5 kg (Oct 1)` (by name, tiles or not); Ride
  `Moving time 128 min` (its distance's line left to the `Longest ride`
  tile).

The foot's `Same again` repeats the last session (§7.4).

### 8.6 Number (`TrackerBody.jsx#NumberWeek`; `weekStats`)

Page only, and never for a Books or Films tracker (its shelf or diary
stands in, §7.3): `This week`, a list labelled `This week in figures` of
`ListRow(size: .sm, title:, value:)`:

- yes/no: `Days done` `{k} of {d}`; `Days missed` `{n}` (= this week's
  logged entries minus the done ones: a recorded miss, never a day with
  nothing logged);
- rating: `Average` `{3.3}` or `Nothing yet`; `Days rated` `{n} of {d}`;
- a measurement: `Average` `{71.4 kg}` / `Nothing yet`; `Lowest to
  highest` `{70.8} to {71.9 kg}` (two readings or more); `Days logged`;
- a count, a counted source, a summed goal or a limit: `Total` `{14.1 km}`;
  `Best day` `{8 km}` (when any); `Days logged` `{n} of {d}`.

`{d}` is the days of this Monday week up to today.

A row a metric tile already prints is left out (`metricYields(…).weekRows`,
§7.3), and the section goes when no row is left.

### 8.7 Workout (`WorkoutParts.jsx`; `trackerPage.workoutBestRows`; P8.5, D-28)

No artboard: a workout's page is the form's drawn with the same
primitives (spec §6 "Workouts"). Page only (not the inspector). A workout
has **no Last session** section: History's first rows say it, each one
line (§7.5).

`Best` (`SectionBlock(title: "Best")`, a list labelled `Best so far`):
`ListRow(size: .md, title: label, subtitle: meta, value:)` per row of 05's
`workoutBestRows(tracker, entries, tiles:, ctx:)`: `Longest` (the longest
distance, with its day) and `Fastest` (the best pace, a ride's speed;
09's `workoutBests`). `Longest` goes when a shown tile is the all-time
longest distance (`Longest run`), `Fastest` when a shown ratio tile prints
the same figure, and both while a private distance (or, for Fastest, a
private moving time) waits for the parts; the section goes when no row is
left. Vectors (node, metric, `--variant workouts`; scratch `v1.mjs`,
`v8.mjs`): with the default metrics shown, Running `Fastest` `4:45 /km`
meta `Oct 15` (Longest left to the `Longest run` tile), Cycling `Fastest`
`29.5 km/h` `Oct 12`, Pool swims `Fastest` `1:45 /100 m` `Oct 14`; with no
tiles, Running `Longest` `21.1 km` `Oct 5` and `Fastest` `4:45 /km` `Oct
15`, Cycling `Longest` `80.2 km` `Oct 9`, Pool swims `Longest` `2,500 m`
`Oct 7`. Imperial Running `Fastest` `7:39 /mi`.

The rest of a workout's page: the head (§7.6), the route (§7.12), the
default metric tiles less what the head says (§7.3, §7.11), the month in
its sport's words (§7.3.1), History's one-line rows (§7.5), the foot's
`Log a {run}` and `Same again` (§7.4), and `Import` (§7.2, §7.13).

---

## 9. Someone else's tracker (`RemoteTracker.jsx`; `useRemoteRecord`, `useSpaceRecord`)

Shown at a tracker's permalink when the record is not in your repo. Read
only, with **Track this too** (D15) to make your own copy.

### 9.1 Reading it

- Public (`useRemoteRecord`, ported inside `RemoteTrackerViewModel`):
  `IdentityResolver.getRecordFromPds(did, collection: nsid, rkey:)`
  (03-services; the web's `utils/didResolver.js#getRecordFromPds`; PDS,
  unauthenticated), giving `{ record, status, busy, retry }` with status
  `idle | loading | ready | offline | missing | failed`:
  - `idle` (reads nothing) without all of did, nsid and rkey, or while
    `space` is set;
  - offline it starts no read (`offline` until it has one); coming back
    online reads again without blanking what it shows;
  - a throw is `missing` only when something answered no (05's
    `TrackerPage.remoteReadFailure(e) == .missing`: the PDS has no such
    record, the PLC directory has no such account or a tombstone, the
    handle no longer resolves, a DID it can't resolve or with no PDS), and
    `failed` when nothing answered (a network error, a 5xx, 408 or 429, a
    timeout, a page that isn't JSON); a failed re-read leaves a record it
    already read on screen;
  - `retry()` reads again; while it runs the failed state stays on screen
    with `busy` set, so the Try again that asked keeps focus;
  - a record read for another address (the view reused) is never shown.
- In a space (`useSpaceRecord`): `SpaceService.readAcrossMembers(space:,
  collections: [nsid], dids: [did])` (03-services; the backend's space
  credential, NET, `POST /spaces/read`), then the one record whose `did`,
  `rkey` and collection match. `{ status, reason, record, busy, retry }`,
  status `idle | loading | ready | unavailable` (the page treats
  `unavailable` as `missing`); reasons `unsupported`, `personal`,
  `offline`, `refused`, `signin`, `signedout` (nobody is signed in: said
  at once, no read), `missing` (answered without it), `partial` (a
  member's server didn't answer), `error` (anything else, via
  `spaceReadReason`). It never reads where it can't work (signed out, spaces
  off, someone else's personal space, offline), and a record already read
  stays shown through a later `partial` or `error`. `retry()` reads again
  after `error` or `partial`, keeping that answer on screen with `busy`
  set.
- **Blocks first** (13's `BlockSet.blockedBy(viewer:owner:)`, the port of
  `useBlockedBy`: `{ known, blocked, iBlocked, failed, busy, retry }`;
  `known` at once for your own tracker or with no viewer): a tracker that
  could be shown waits for the
  block read, so a blocked pair never sees it meanwhile. Still out, the
  page stays loading; failed, it says it didn't load (§9.2).
- **Its entries, for its metric tiles** (P8.2; `useRemoteEntries`, ported
  inside `RemoteTrackerViewModel` or as `RemoteEntriesReader`, app target):
  read **only** for a record carrying a metric it may show (08's
  `metricShownToOthers(tracker, metric)`: none reading a private column),
  and only once the block read has answered with no block (`known`, not
  `blocked`, not `blockedBy`). `{ entries, status, busy, retry }`, status
  `idle | loading | ready | offline | failed | partial`, entries in
  `byEntryTime` order (03), empty until ready:
  - public: the owner's PDS, unauthenticated (03's
    `IdentityResolver.resolvePdsEndpoint` and `listRecordsFromPds` over
    the `…entry` collection, `limit: 100`, every page until one comes back
    with no cursor or no records, since a number entry's rkey is a hash
    and the rest are TIDs, so no page order is date order), keeping the
    records whose `value.tracker` is this URI; past
    100 pages it stops and says `partial` (never a figure from part of the
    history);
  - in a space: 03's `SpaceService.readAcrossMembers(space:, collections:
    [entry], dids: [did])` (NET, the backend's credential), the member's
    rows for this tracker; a member's server that didn't answer is
    `partial`; signed out it stays `idle`;
  - `idle` and no read without the did and URI, or when not enabled;
    offline it starts no read (`offline` until it has one); coming back
    online reads again without blanking; a failed or partial re-read keeps
    the entries shown; `retry()` keeps the failed state on screen with
    `busy` set; entries read for another address are never shown.
- The way back: in one of your groups, the group (by its name, else
  `Group`); else the owner's profile (`Profile`); else Friends (`Friends`).
  Signed out: §9.4.

### 9.2 States

- **You blocked the owner** (your own blocks, or the AppView's row until they
  are loaded, 00 C-251): sub-page titled `Tracker`; `EmptyState(icon:
  .block, title: "You blocked {person}", message: "You won’t see each
  other’s check-ins, likes or replies here.")` with `Unblock` (secondary
  sm) → `store.unblockUser(did)`. `{person}` = display name, else
  `@handle`, else `this account`.
- **They blocked you** (once the AppView can say): `This tracker isn’t
  available` (announced) / `You and this account can’t see each other’s
  check-ins, likes or replies here.`
- **Loading** (status `idle` or `loading`, or a showable tracker whose
  block read is still out): `TrackerSkeleton(remote: true)` (§7.10).
- **Can't be shown**: a sub-page titled `Tracker` with one
  `MissingRecordView`, always announced (it follows the loading page), whose
  `why`, title and line are, first match wins:

  | Case | `why` | Title | Line |
  |---|---|---|---|
  | the block read failed, offline | `.offline` | `This tracker needs a connection` | `It opens once you’re back online.` |
  | the block read failed, online | `.failed` | `This tracker didn’t load` | `FAILED_LINE`; Try again reads the block read again |
  | public, status `offline` | `.offline` | `This tracker needs a connection` | `It opens once you’re back online.` |
  | public, status `failed` | `.failed` | `This tracker didn’t load` | `Its owner’s server didn’t answer. Try again in a moment.`; Try again → `retry()` (busy while it reads) |
  | public, status `missing` | `.gone` | `This tracker is gone` | `It may have been deleted, or the link is wrong.` |
  | public, read but not a tracker kind this app knows | `.gone` | `This tracker is gone` | `It isn’t a kind of tracker this app can show.` |
  | space, reason `offline` | `.offline` | `This tracker needs a connection` | `remoteSpaceWhy(reason)` |
  | space, reason `error` or `partial` | `.failed` | `This tracker didn’t load` | `remoteSpaceWhy(reason)`; Try again → the space read's `retry()` |
  | space, any other reason | `.gone` | `This tracker can’t be shown` | `remoteSpaceWhy(reason)` |

  `remoteSpaceWhy` (06): `unsupported` `It’s kept in a private space, and
  private spaces aren’t available on this account.`; `personal` `It’s kept
  in someone’s own private space, which only they can open.`; `offline`
  `It’s kept in a private space. Opening it needs a connection.`;
  `refused` `It’s kept in a private space, and only its members can open
  it. This account isn’t one of them.`; `signin` `It’s kept in a private
  space. Sign in again to open it.`; `signedout` `It’s kept in a private
  space, which only its members can open once signed in.`; `missing` `It
  isn’t in the private space any more. Its owner may have deleted it.`;
  `partial` `It’s kept in a private space, and its owner’s server didn’t
  answer. Try again later.`; anything else `It’s kept in a private space,
  and it couldn’t be read just now. Try again later.`

### 9.3 The page

- `SolidHero` in its colour: eyebrow `Someone else's tracker`, glyph, the
  name (`Untitled`) as `h1`, its description. Back row actions: the sync
  words (phone) and, unless it is yours, a `MoreMenu(label: "More: report
  {name} or block {person}")` (`More: block {person}` when it can't be
  reported) with `Report this tracker` (the report sheet, moderation port
  file) and `Block {person}` (block icon; the block flow with Undo).
- Panel, first: **its metric tiles** (§7.11; no artboard, spec §6
  "Metrics"), read only, signed in and out: 05's `metricTiles(tracker,
  ready ? viewerRows(tracker, entries) : nil, now:, hide: { !metricShownToOthers
  (tracker, $0) })` (08's `viewerRows`: never a private column's value,
  even an old row's), with no `skip` (there is no head here, so a workout
  shows all its metrics, a new one's four defaults), each figure in the
  viewer's units (the owner's pinned unit applies only to the owner, never
  signed out); `hold` = the read's status (nil when `ready` or `idle`),
  `busy` and `retry` from it. Until ready, every tile waits (nil entries:
  `pending`). An off-your-profile column shows here (this page is not a
  broadcast surface); a private one never does, the owner's own public
  page included; in a group's space every column shows. Vectors (node,
  metric, viewer another DID; scratch `v9.mjs`): Running `This week’s
  distance 27.5 km`, `Pace this month 5:30 /km`, `Longest run 21.1 km`
  (`All time`), `Runs this week 4`; private-fields Ride `This week’s
  distance 27.50 km` (`At least 60 km`), `Longest ride 44.30 km`, `Speed
  22.4 km/h`, `Pace 2:37 /km`, `Calories this week 613 kcal` (off your
  profile: shown) and no heart-rate tile (private).
- **No pace** (P9.2, D-30; spec §6 "Pace toward a goal", §10.33): no Pace
  and no Checkpoints (§7.14), no head and so no pace note or mark, and
  the tiles' `skip` has no `planFigureSpec` (a tile repeating the goal's
  figure shows), signed in and out, the owner's own public page included.
  The goal's date still shows in its words: the Goal row below.
- Then a list `About this tracker`: `What it tracks` (`Yes or no`, `A
  count`, `An amount`, `A rating`, `A timer`, `Notes`, `Rows of fields`,
  `Games and matches`, `Steps`; a workout its sport's plural, capitalised:
  `Runs`, `Rides`, `Swims`, 09's `sportOf`; a Books or Films tracker
  reads by its input, `An amount`, with no `Kept in` row and no shelf or
  diary, signed in and out, the owner's own public page included: the
  web's behaviour at `7ad3c23`, an open question in §12.4); `Goal` (`goalRowWords`, a
  goal that builds over time with its span: `24 books in all by Dec 31`,
  `12 films from Jul 10 to Oct 8`; 04's `goalClause`, §2.10; as on your
  own page, 05's `TrackerPage.goalRowWords(t, now:, cal:, locale:,
  viewer:)` with the page's `now`, §7.3.2); in a space `Who
  can see it` `A private space` with the group's name as subtitle (opens the
  group when you are in it); `Whose it is` `See their profile` → their
  profile.
- In a space: `PrivacyNote(kind: .space)` `Only the group’s members can ask
  for it.` + the not-encrypted sentence.
- **Once you track it** (one of your trackers names this one as its
  `source`: `store.trackers.first { $0.value.source?.uri == uri }`): a
  secondary `Tracking it` with a check icon (stroke 2.6), a link to your copy
  (`openTracker(copy.uri)`), accessibility label `Tracking it. Open your
  copy of {name}`; no line, no second copy.
- Otherwise, when a copy is allowed (public; or in a group you are in whose
  type takes trackers), the line and the primary `Track this too`. Until
  the store's list of your trackers is known (05's
  `OwnRecords.ownRecordsState(store, online:)`, the web's `useOwnRecords`),
  no copy in it proves nothing, so the action holds, by 13's
  `TrackThisToo.waits` (the port of `trackToo.js#TRACK_TOO_WAITS`):
  - `.wait`: the line as below, the button busy with the busy label
    `Loading your trackers`;
  - `.failed` / `.offline`: the line becomes the reason (`Couldn’t load your
    trackers, so whether you track this already isn’t known.` / `Your
    trackers load when you’re back online, and then you can track this
    too.`), the button stays focusable but holds (the `aria-disabled` rule),
    and a press toasts that same sentence (info);
  - `.known`: the line `Track this too makes your own copy: the same setup,
    none of their entries.` (`Track this too makes your own copy in this
    group: the same setup, none of their entries.` in a space) and the
    button (busy `Copying`). **Outside a space a health tracker asks first**
    (D-35; `WhoCanSeeAsk`, `OverlayCenter.askWhoCanSee`,
    `Screens/Shared/WhoCanSeeSheet.swift`): a sheet `Who can see {Sleep}?`,
    `Public` and `Off your profile` with neither chosen, `Cancel` and a
    `Track this too` that waits for a choice; then `Who can see its heart
    rate` for a workout that would be Public (alone, `Who can see {Running}’s
    heart rate?`). Put away, nothing is copied. Then: `store.copyTracker(substrate,
    foreignCopy(value), source: {uri, did}, space: space ?? nil,
    visibility: space ? nil : defaultVisibility)` (`foreignCopy` drops
    `share`, `engagement`, step links and done, and, at `ddecb23`, a
    unit pin, a column's visibility and `routes`; it keeps metrics, a
    workout's `entryMode` and `sport`, and a connection: 05); toast
    `{name} is in your trackers now.` (success, 3 s). A kept connection
    is re-stamped by 02's `copyTracker` (`connectedAt` now, `backfilledAt`
    dropped), so a copy of someone's Books or Films tracker is a Books or
    Films tracker of your own: it counts your own Bookhive or Popfeed
    records from now, and its past only once you ask in its settings
    (§10.9). This is the web's behaviour at `7ad3c23` (an open question
    in §12.4). Vectors (`--variant library`; scratch `12b/remote.mjs`):
    Books' and Films' `What it tracks` read `An amount`, their `Goal` `No
    goal`; `foreignCopy` keeps the connection whole, and 14's `libraryOf`
    reads the copy as `books` and `films`. Then open the copy with the made toast
    (`openTracker(uri, madeToast:)`, §1.2), so a copy the server refuses
    says so on its page and this toast goes.

### 9.4 Signed out (D-22; `Tracker.jsx#PublicTracker`, `RemoteTracker.jsx` with `useSignedOut`)

Signed out (`\.isSignedOut`, 11), a tracker's permalink and its `/history`
are public pages in 11's public layout (`PublicBar`, no tabs, no sidebar,
no running clock, no sync words, no shortcuts). `TrackerRouteView` never
looks in the store (it never starts without an account) and draws, for
**every** tracker, the owner's own included:

- `uri` known → `RemoteTrackerView(uri)` in its signed-out form below;
  `/history` draws the same page (there is no public history list).
- `uri == nil`, `.resolving` (or `.ready` before the uri) →
  `TrackerSkeleton(remote: true)`.
- `uri == nil`, `.missing` / `.offline` / `.failed` → §7.1's Unresolved
  cards, except the way on: `.missing` offers `What is Ethogram?`
  (secondary, small → the landing; `AppInfo.name`) unless the back slot
  already is that link (a phone opened cold with no owner to go back to),
  and never `All trackers` (Trackers is not public); `.offline` and
  `.failed` offer none (`.failed` keeps Try again).
- Navigation title: the tracker's name (`Untitled` when nameless) once the
  page shows it, else `Tracker` (the web's tab `{name} · Ethogram` /
  `Tracker · Ethogram`).

**Back** (`nav.js#usePublicBack` with the owner's profile as the parent
`{ profilePath(did), "Profile" }`; the native mapping is 11 §2.15's): the
web pops when pushed from another public page, and opened cold the owner's
profile replaces the page (`Profile`) and then counts as the visit's first
page. Natively a received link to a tracker builds the stack `[the owner's
profile, the tracker]`, so the system back pops to the profile with the
back title `Profile`. With no account behind a handle there is no parent:
at the stack's root the leading item is, on iPhone, `What is Ethogram?`
(a plain text button to the landing that carries this address, so the
landing's Sign in still returns here), on iPad nothing (the banner's
brand). Never Friends, Groups or Trackers.

**The page** is §9.3 with everything that needs an account dropped:

- eyebrow `{person}’s tracker` (06's `personWords`: the display name, else
  `@handle`) once the owner's profile answers with either, else `Tracker`
  (signed in it stays `Someone else's tracker`);
- no back-row actions: no sync words, no `MoreMenu` (no report, no block)
  and none of its sheets;
- the About rows as signed in (`Whose it is` → their profile, a public
  page);
- no `Track this too`, no `Tracking it`, no line about copying;
- no pace and no checkpoints, as signed in (§9.3);
- the blocked states cannot arise (there is no viewer); the block read is
  `known` at once.

Nothing on it writes; the store's no-account guard (02's `noAccount`) would
refuse any mutation in any case. A `/space/…` tracker link is not public:
signed out it shows the sign-in (and `useSpaceRecord` answers `signedout`
at once if reached).

---

## 10. A tracker's settings (`TrackerSettings.jsx`, `settings/*`; `useTrackerSettings`, `useTrackerSettingsPreview`, `useTrackerSettingsReveal`, `utils/trackerForm.js`, `utils/trackerSettings.js`)

Everything settable at create is editable here (P4.5), as sections of rows
over **one draft with one Save** that writes only what changed. What is
fixed once you log says why. Not drawn; built from D8 to D10 and the rows.
Phase 8's parts have no artboard either (P8.1 to P8.7): Measures and a
measured Unit (§10.5), Sport (§10.4), the Areas choice (§10.4), a form
column's and a workout column's Who can see it (§10.5.3, §10.5.6), Routes
(§10.5.6), the Metrics section (§10.6.1), the export's private notes
(§10.10) and the stops-counting words (§10.11) are built from the JSX,
spec.md §6 and this section, reusing the rows, cards and steppers around
them (§12.3 item 14); so are P9.2's: the goal's plan, Counts, By when and
Checkpoints (§10.6, "The plan"), and the checkpoint blockers (§10.11); and
P10's: a Books or Films tracker's From another app, which is 14's
`LibrarySectionView` (§10.9, 14 §6).

### 10.1 Entry, route, title

- `AppRoute.trackerSettings(uri:, section:)`, pushed from the page's
  `Edit`, the inspector's `Edit`, any about row (`Goal`, `Who can see it`,
  `Finish by`, `Counts`, `Kept in`), a row's context menu, the deep links
  `…/edit` and `…/edit/:section`.
- `section` ∈ `details`, `input`, `goal`, `metrics`, `checkins`,
  `sharing`, `connection`, `more` (anything else = the whole page; the
  order is the page's; natively also 25's `health`, after `connection`,
  the Apple Health section, whose rows and actions are 25 §5.2's, with
  26 §1.4's `History` row, `Change how far back` or `Choose earlier
  {runs}`, and `Stop copying earlier {days}`; 00 §3.14's
  `TrackerSettingsSection` still lacks `metrics`, a For 00 item below). The whole page is
  titled `Settings`, back to the tracker (its name); one section is titled
  by its section (`Details`, `How you log it` (`Steps` for a project),
  `Goal`, `Metrics`, `Check-ins`, `Sharing`, `From another app`, `More`) with the
  tracker's name as the kicker and `Settings` as the way back; a lone
  section draws no section heading of its own (the page title names it).
  Metrics is offered (07 `metricForm.metricsSectionOffered(spec,
  draftMetrics)`, `spec` the tracker as Save would leave it) for a number
  amount or counter (connected ones too), a time tracker and a form
  (a workout too), and for any other tracker only while it holds a metric
  (so a hand-made record's metric on a yes or no can still be removed);
  where it isn't offered the whole page has no Metrics section and
  `…/edit/metrics` shows only the note `Metrics are for amounts, counts,
  time and forms.` (the settings note: caption size, medium weight, `dim`). Vectors (node, `s1.mjs`, no metrics /
  one metric): yes or no `false`/`true`, count `true`/`true`, amount
  `true`/`true`, rating `false`/`true`, connected `true`/`true`, time
  `true`/`true`, notes `false`/`true`, form `true`/`true`, game
  `false`/`true`, project `false`/`true`.
  Once the tracker is known the title's accessibility label adds its name:
  `{title}, {name}` (`Settings, Run`, `Goal, Run`; the web draws the word
  and reads one hidden run, and its tab says `Goal, Run · Ethogram`).
- **Add a checkpoint from the page** (P9.2, D-30; the web's
  `…/edit/goal?add=checkpoint`, `TrackerSettings.jsx`): the page's `Add`
  and `Add a checkpoint` (§7.14) open the Goal section with a one-shot
  request to add a checkpoint. Natively the request is not part of the
  route: the mover `openTrackerSettings(uri, section: .goal,
  addCheckpoint: true)` (11 §1.2) inserts the tracker's URI into 11's
  `RouteHints.addCheckpoint` (a `Set<String>`, a one-shot seed) as it
  pushes `.trackerSettings(uri:, section: .goal)`, and a universal link
  with `?add=checkpoint` on `…/edit/goal` inserts the same (11 §1.3);
  another section, or no router yet, sets nothing. The settings view
  takes it once as it appears, `hints.addCheckpoint.remove(uri) != nil`,
  only for `section == .goal`, and passes it to
  `GoalFields` as `addCheckpoint` (the Reach card's only; §10.6, "The
  plan"), which adds one checkpoint as the form opens and then marks the
  request used, so going back to the section, a Discard (which starts the
  goal form over) or the form re-reading the goal never adds another.
  The web keeps the same once-only in component state (`addUsed`).
- `…/edit` and `…/edit/<section>` of one tracker share **one draft**: moving
  between them never asks to save. Natively: keep the
  `TrackerSettingsModel` on the stack entry of the whole page and pass it to
  the pushed section view (or hold it in a per-URI cache in `AppRouter`), so
  pushing a section keeps the draft.

### 10.2 States

With no tracker in the store, first match wins (`why =
TrackerPage.missingState(store, online:)`; "yours" is `isMine`):

- A handle in the link that didn't resolve (`uri == nil`, 11's
  `RecordUriState` not `.resolving` or `.ready`), announced:
  - `.offline`: `MissingRecordView(why: .offline, title: "These settings
    need a connection")`, message `They open once you’re back online.`;
  - `.failed`: `MissingRecordView(why: .failed, title: "These settings
    didn’t load", onRetry: retryUri)` (`FAILED_LINE`, Try again asks the
    lookup again);
  - `.missing`: `MissingRecordView(why: .gone, title: "No account has that
    handle", live)`, message `The link may be mistyped, or the handle may
    have changed.`, with `Your trackers` (secondary, small).
- **Not saved** (yours, and in `store.refused`): `MissingRecordView(why:
  .refused, title: "This tracker wasn’t saved")`, message `The server
  refused it, so it isn’t in your account. Make it again.`, with `New
  tracker` (secondary, small → `openCreate()`); `.refusedCard(uri:active:
  true)` (§1.5).
- Loading (the handle still resolving, the store `idle` or `loading`, or
  yours with `why == .wait`): `Loading` labelled `Loading the settings`,
  six skeleton lines.
- Yours, `why == .offline`: `MissingRecordView(why: .offline, title: "This
  tracker isn’t on this device yet")`, message `Its settings need a
  connection to load. They open once you’re back online.`, with `Your
  trackers` (announced).
- Yours, `why == .failed`: `MissingRecordView(why: .failed, title: "These
  settings didn’t load")` (`FAILED_LINE`, Try again: the store's refresh).
- Not here: `EmptyState(icon: .alert, title: "These settings aren’t
  here")`, message `This tracker isn’t in your account any more. It may have
  been deleted, here or on another device.` (yours) or `Only your own
  trackers have settings, and this one isn’t yours.`, with `Your trackers`
  (secondary, small).

While yours isn't here and `status == .error`, the page registers with
`LoadErrorCenter` (§1.5). With the tracker shown after a refresh that
failed, the load line `These settings may be out of date.` (with Try
again) sits over the sections, at most 640 pt wide, computed only once
`status == .ready`.

### 10.3 Layout

- Phone: one column (a `ScrollView` of sections, 32 pt apart = `--s-8`,
  at most 640 pt wide; not a grouped `Form`, to keep Concept D's rows and
  fields), labelled `Settings for {name}` (`this tracker` when nameless).
  The rail is not shown.
- iPad: `PageColumns`: the sections (main) and a rail titled `How it will
  look` with the live preview (§11.6, `always`, `live`: the tracker as Save
  would leave it, the draft's metrics too, over its own entries). At
  `ddecb23` `live` also carries `details`: 05 `boardTiles.metricLines(t,
  entries, now:, wait:)` over the entries already held (not the preview's
  list, so entries not loaded draw no lines), `wait` leaving out a line
  that reads a private column while 08's `privatePartsHold` is set (08
  `fieldPrivacy.metricReadsPrivate`), nil when it has none; the row draws
  them under it as Trackers does (§2.5). The board context carries
  `partsState`, and the whole preview is computed again when the Units
  setting changes. A measured amount's card opens at its unit's places
  (`cardStart`, §13.1).
- **The Save bar**, only while something is unsaved: pinned at the bottom
  through 10's `.scrollFoot { … }` (10 §6.5; the web's `ScrollFoot`, no
  `hint`): a bottom safe-area inset of the sections' `ScrollView`, `page`
  background on a phone and `canvas` on iPad (`.scrollFoot(background:
  Palette.canvas)`; the web's desktop `.save`), hairline on top, with a
  32 pt fade of that background hanging from its top edge while the
  sections run on under it (lifted while a hardware keyboard is
  connected); on
  a phone above the tab bar and, while a clock runs, above the running
  clock strip; a toast sits above the bar, and a focused control never
  sits under the bar or a toast that stays), holding the blocker line when
  Save can't run
  (13/18 at 600 `ink3`, centred, announced) and a row: `Discard`
  (secondary; inert while saving) and `Save changes` (primary full, busy
  `Saving`, disabled with a blocker). Hardware ⌘S saves.
- Focusing a choice card or checkbox by keyboard scrolls the whole card
  clear of the bars (`useTrackerSettingsReveal`): natively, `scrollTo(id,
  anchor:)` the card on `@FocusState` change; VoiceOver focus needs nothing.

### 10.4 Details (`DetailsSection`, `DetailsFields.jsx`)

In order:

0. **Emoji**, beside the Name, on its left (web D-37; `EmojiButton`): a
   label `Emoji` over a square button a field high (`Size.fieldH`, 52;
   radius `field`). With an emoji: the emoji at 26 on the colour's tint
   (`l.tint`, the tracker's colour as picked so far). With none: a 20pt
   plus on `surface` inside a field's line. Named `Emoji 🎸, change it` or
   `Pick an emoji` (`DetailsMark.buttonName`); its label and the Name's are
   read too, as two on one line are (`namesItsControl()`, 10). It opens
   Pick an emoji
   (§10.4.1) with the name for its suggestions; a pick sets the draft's
   `icon`. What it shows is `draftEmoji(draft, mode)`
   (`DetailsMark.emoji(_:isSettings:)`): the draft's own emoji, else in
   settings the stand-in every screen draws for the tracker (05 2.7.5,
   never written until one is picked), else in New tracker nothing: a new
   tracker has to have its own. In New tracker a press of the primary that
   is stopped for want of one opens the sheet (§11).
1. `ConceptField(label: "Name", maxLength: 100, placeholder:)`; the
   placeholder by kind (`namePlaceholder`): `Floss` (yes or no), `Water`
   (count), `Run` (amount), `Mood` (rating), `Reading` (timer), `Garden log`
   (a line), `Journal` (a page), `Workout` (pick a word), `Strength` (form),
   `Darts` (game), `Kitchen reno` (project), else `Tracker`; from another
   app the source's name (`Bluesky posts`, the NSID's last part
   capitalised, else `Posts`); a workout its sport's name (09
   `workout.SPORTS`: `Running`, `Cycling`, `Swimming`, `Walking`,
   `Hiking`, `Rowing`), `Running` while none is chosen; a Books or Films
   tracker its library's name, `Books` / `Films` (P10; 14's
   `Library.info(id).name`, after the source's name and before the
   sport's: the web's `nameExample`).
   - **Sport** (settings only, a workout only, right after Name;
     `SportField`): `SelectMenu(label: "Sport", lead: "Sport", look:
     .outline)` of `Run`, `Ride`, `Swim`, `Walk`, `Hike`, `Row`; a stored
     sport the app doesn't know is listed first, its id capitalised
     (`ski` → `Ski`), and with none stored a disabled `Choose one` comes
     first. Choosing one is 05 `trackerForm.setSport(draft, sport,
     locks:)`: the metrics still exactly the old sport's defaults are
     re-worded for the new one (one renamed, given a target or edited is
     kept), a cadence column not logged yet takes the new sport's unit (a
     ride's rpm; a logged one keeps its own), the goal is untouched and no
     stored figure changes (vector, `s2.mjs`: Run → Ride re-words `This week’s distance`, `Pace
     this month`, `Longest run`, `Runs this week` to `This week’s
     distance`, `Speed this month`, `Longest ride`, `Rides this week`).
     There is no artboard for it.
2. `ConceptField(label: "What the check-in asks", maxLength: 120,
   placeholder: questionFor(shape))` (the question the check-in words from
   the name, file 11 §4.4). Absent for a tracker that logs itself (05's
   `TrackerForm.logsItself(kind: TrackerForm.kindOf(draft))`: from
   another app, Books or Films); a stored question is kept, and asked
   again once it is disconnected.
3. `ConceptTextArea(label: "Description", note: "optional", rows: 2,
   maxLength: 1000)`.
4. `Colour` (web D-37): `Swatches` of the six labels and **Any colour**
   (10 §9.4's `more`; surface `page` on a phone, `canvas` on iPad). The
   colour is `colorIdOf(draft.color)`; one of the six is the chosen
   swatch. Any other (grey, or a hex of the owner's own) is worn by the
   Any colour circle, named `Any colour, Grey chosen` or `Any colour,
   #C2267A chosen`, and a hex is also said beside the label as its note
   (`Colour  #C2267A`; `ColourPickerWords.fieldNote`, `more`). Pressing
   the circle opens Pick a colour (§10.4.2) on the colour, with the
   sample's emoji `draftEmoji(draft, mode) || emojiFor(draftAsTracker(draft))`
   (`DetailsMark.sampleEmoji`) and the name. Before D-37 this was seven
   swatches, and a hex was drawn as its nearest label.
5. (Gone with D-37: `Emoji`, note `optional`, a `PickGroup` of suggestions
   in settings and on the one page. The emoji is item 0, on every step
   that has Details.)
6. **Areas** (`FolderChoice`, D-27; the records are folders): the areas it
   can be in are 05 `trackerForm.folderChoices(folders, tracker:,
   partSpace:)` (08 `areas.areaFolders`: same repo, never a group's
   descriptor; for a tracker in your private space only where an area's
   private part can be written). With some, a checkbox list legend `Areas`
   (each row the area's name, `An area` when nameless) then
   `ConceptField(label: "New area", note: "optional", maxLength: 100)`
   (Return never submits); with none, the label `Areas` over just the field
   (placeholder `Body`). Where it can't be in one, the label `Areas` over
   one note in place of the choices (05 `trackerForm.AREA_CHOICE_NOTES`):
   a tracker in a group's space `A tracker in a group’s space can’t be in
   an area.`; one in your private space where the area's part can't be
   written (`partWritable` false) `Your private space isn’t available here,
   so this tracker can’t join an area.` A tracker in your private space
   that can be in one adds, under the field, `An area’s name is in the
   public record. Which areas this tracker is in stays in your private
   space.` (`AREA_NAME_PUBLIC_NOTE`), which also describes the New area
   field (`.accessibilityHint`). The section takes `spaceKind`
   (`.personal`, `.group`, nil; 05 `trackerForm.areaSpaceKind`) and
   `partWritable` from the model (§13: `TrackerSettingsDraft`,
   `CreateTrackerState`). The words were `Folders`, `New folder`, `A
   folder` and `Folders are public records, so a tracker in a space isn't
   filed in one.` before `ddecb23`.

#### 10.4.1 Pick an emoji (`screens/shared/EmojiSheet.jsx`, `utils/pickers.js`; web D-37, no artboard)

A sheet: every emoji there is, in nine groups, searched by name and
keyword. Title `Pick an emoji`.

- **The search and the groups stay put** over the grid (the web's
  `toolbar` slot of the sheet): a search field `Search every emoji`
  (focused when the sheet opens on the web; not on iOS, where that would
  raise the keyboard over the grid), then nine tabs, one per group of
  `constants/emojis.js#EMOJI_CATEGORIES` (`EmojiCatalog.categories`: each
  an emoji as its mark, named by the group's label; the open one on `fill`
  over a 2pt `ink` line), a tablist named `Group`. The tabs are hidden
  while a search is typed. The sheet opens on the group its emoji is in
  (`emojiGroupOf`), the first with none.
- **The grid** (named `Emoji`), cells 44 square at 26, the chosen one on
  `fill` inside a 2pt `ink` ring, each cell's name the emoji's own
  (`spoken`). With nothing typed: `Suggested for {name}` (`Suggested`
  with no name), up to 8 from the name's words
  (`suggestEmojis(name, EMOJI_SUGGESTIONS)`, the general ones when no
  word names one), then the open group under its label. Typing searches
  every emoji (`searchEmojis(query)`, at most `SEARCH_LIMIT` 300 drawn):
  the answers alone, under a line when there is something to say
  (`searchNote`): `No emoji for “{q}”. Try another word.`, or `The first
  300 of {n}. Add a word to narrow it.`, announced when it comes.
- **Choosing.** A press chooses a cell; the primary takes it: `Use 🎸`,
  or `Pick an emoji` (disabled) while none is chosen (`useEmojiWords`).
  `Cancel` beside it. Return in the search chooses its first answer, and
  Return again uses it (a first answer already chosen is used at once), so
  the search keeps the keys while a word is in it.
  On the web a double click uses a cell at once and the arrow keys walk
  the grid; neither is on iOS (C-289).
- Swift: `Screens/Shared/EmojiSheet.swift` (`EmojiSheet(value:name:onPick:)`
  in a `SheetScaffold`, the search and tabs its `toolbar`, 10 §9.7, over a
  lazy grid) over TrackerKit's `EmojiPick` (the query and its answers, the
  open group, the chosen emoji, `suggested(for:)`, `inGroup`, `note`,
  `useWords`, `canUse`, `submitSearch()`) and `EmojiPickerWords`
  (`Util/Trackers/TrackerPickers.swift`; `TrackerPickersTests` against the
  web's answers in `tracker-marks.json`). The search and tabs stand still:
  while the grid scrolls, as answers come and go, and with the keyboard up;
  opening a group or typing a letter takes the grid back to its top. Where
  the head scrolls (the largest text, a phone on its side) they scroll with
  it. A pinned header in the grid itself does not do: typed in from far
  down, the sheet went blank
  (`NewTrackerTests.testTheEmojiSearchKeepsItsPlace`).

#### 10.4.2 Pick a colour (`screens/shared/ColourSheet.jsx`, `ui/ColorField`, `utils/pickers.js`; web D-37, no artboard)

A sheet: any colour, or one of the seven the app always had. Title `Pick a
colour`.

- **The sample** at the top is the tracker as its screens draw it in the
  colour being picked: a check-in card's head on the solid (the emoji on
  a 40pt white circle, the name in `l.onSolid`), then a row on `page`
  (the emoji on a 36pt tint tile, the name, a `Log` pill in `l.ink` on
  `l.tint`). The name is `Your tracker` when there is none
  (`ColourPick.sampleName`). Decorative.
- **The colour.** On the web a colour field (saturation by brightness,
  `ui/ColorField`) and a hue slider, kept as HSV. **On iOS the system's
  `ColorPicker`** (`supportsOpacity: false`), one row labelled `Any
  colour` that opens the system's own picker (grid, spectrum, sliders,
  the eyedropper) (C-287; owner question I-135). What comes back is
  brought to sRGB and rounded to a hex.
- **Hex**: a field holding the colour as `#RRGGBB`, upper case, at most 7
  characters. Typing a hex (three or six digits, with or without `#`)
  moves the colour; anything else leaves it, and once the field has been
  left says `Use six letters or digits: 0 to 9 and A to F.` (`HEX_ERROR`).
  Under it, only for a colour drawn a shade off the pick (05/10 §3.3.1's
  `nudged`): `Drawn a little darker, so the words on it stay readable.`
  or `… lighter, …` (`adjustedNote`). The record keeps the pick.
- **Or one of these**: `Swatches` of the seven, grey last
  (`PRESET_COLOURS`), on the sheet's surface. Pressing one chooses that
  label (the hex field shows its solid in the theme on screen); moving
  the colour or typing a hex leaves the labels for a colour of the
  owner's own, except a move to the very colour a label already stands
  at, which keeps the label.
- `Cancel`, `Use this colour`: a label id, or the hex. Return in the Hex
  field is `Use this colour`. Nothing is written until the form it was
  opened from is saved.
- Swift: `Screens/Shared/ColourSheet.swift`
  (`ColourSheet(value:emoji:name:theme:onPick:)`) over TrackerKit's
  `ColourPick` (`preset`, `hex`, `text`, `touched`; `move(to:)`,
  `type(_:)`, `leaveHex()`, `choose(_:theme:)`, `label`, `result`,
  `error`, `note`) and `ColourPickerWords`. `ColourPick` keeps a hex and
  no HSV: the web's field needs HSV to hold a hue at black or white, and
  the system picker holds its own state.

### 10.5 How you log it (`InputSection`, `InputFields.jsx`, the editors)

1. **How it's logged** (`HowLogged`; not for a project; not shown in New
   tracker's one page):
   - an unconnected number tracker with nothing logged:
     `SelectMenu(label: "Logged as", lead: "Logged as", look: .outline)`
     (its name is its visible lead) with `Yes or no`, `A count`, `An
     amount`, `A rating`;
     changing it drops the goal (rating seeds 1 to 5; anything but an amount
     resets the precision to whole numbers and drops what it measures,
     `dimension` and `unitPick`: only an amount measures); a draft holding
     metrics takes 07 `metricForm.metricsOnInputSwitch(metrics, from, to)`
     (none on a yes or no or a rating; an amount's targets go when it
     becomes a count, or back; vector `s4.mjs`: amount → count keeps both
     sample metrics, amount → rating leaves `[]`);
   - otherwise a read-only row `How it's logged` · `{Yes or no|A count|An
     amount|A rating|Time spent|A line|A page|Pick a word|A form|A workout|
     A game|Counted from another app|Kept in Bookhive|Kept in Popfeed}`
     (05 `trackerForm.inputWords`; P10's `Kept in {app}`) and, for a
     measured amount once logged (`locks.dimension`), a second read row
     `Measures` · `{Distance}` (07 `units.DIMENSIONS[d].label`) over the
     same lock line; with, when connected and not a library, the lock line
     `Disconnect it under From another app to log it by hand.`, or, when
     logged, `Fixed once you log: {n} entr{y|ies} already use it. Duplicate
     the tracker to start fresh.` (lock icon 14, 13/18 at 600 `ink3`). A
     Books or Films tracker has no lock line: it is never logged by hand,
     and the row says where it is kept (check-tracker-form.mjs group "Books
     and Films (D-31) …", line 89: `inputWords` → `Kept in Bookhive`,
     `Kept in Popfeed`).
2. **Unit and precision** (`UnitPrecision`; amount, count, from another
   app): an amount not yet logged (no `locks.dimension`) first has
   **Measures** (`MeasuresSelect`, D-24): the label `Measures` over a
   field-look `SelectMenu` of `Something else`, `Distance`, `Weight`,
   `Volume`, `Length`, `Elevation`, `Temperature`, `Speed`
   (`MEASURE_OPTIONS`); while one is chosen the label carries the note
   `fixed once you log` (`MEASURE_FIXED_NOTE`, part of its name). It stays
   in one place whatever it measures, so choosing keeps its focus.
   Choosing is 05 `trackerForm.setMeasure(draft, dimension)` (`""` is
   Something else; it moves the goal and the metric targets with it).
   - **Measured** (05 `trackerForm.draftMeasure(draft)` non-nil): the free
     text `Unit` and `How precise` are replaced by `MeasuredUnit`: the
     label `Unit` over a field-look `SelectMenu` of that dimension's units,
     each its own word (07 `units.unitsForDimension`: distance `km`, `mi`,
     `m`, `yd`; weight `kg`, `lb`, `g`, `oz`; volume `ml`, `L`, `fl oz`;
     length `cm`, `in`, `mm`, `m`, `ft`; elevation `m`, `ft`; temperature
     `°C`, `°F`; speed `km/h`, `mph`; `s1.mjs`) →
     `trackerForm.setMeasureUnit` (the owner's pin; it re-expresses the
     picks and moves no stored figure). It has no precision of its own.
     Once logged a measured amount keeps this Unit open (a pin never
     changes a stored figure) and reads what it measures under How it's
     logged.
   - **Not measured**: `ConceptField(label: "Unit", maxLength: 16,
     placeholder: "km" (amount) / "glasses" (count) / the source's plural
     (another app))` beside, for an amount (or a connected total),
     `PrecisionField`: `Segmented(kind: .radio)` labelled `How precise`
     with the note `fixed once you log`, items `5` · `5.2` · `5.25` (a
     stored precision over 2 adds its own, e.g. `5.250`); once logged the
     other items are disabled. Changing precision rescales a goal and the
     value metric targets (`setPrecision`). For a count: `Each tap adds`,
     a `ConceptStepper` 1 to 100.
   - **Measure as** (`MeasureOffer`): an unmeasured amount not yet logged
     whose typed unit the app knows (07 `units.recogniseUnit`: `km` →
     distance km, `kg` → weight kg, `lbs` → weight lb, `miles` → distance
     mi, `°C` → temperature, `mph` → speed, `ml` → volume; `glasses` →
     nothing; `s1.mjs`) gets an outline small button `Measure as
     {distance|weight|volume|length|elevation|temperature|speed}` (the
     dimension's label lower-cased, so mass reads `weight`) under the
     unit. It is only offered, never applied by itself; taking it sets the
     measure and unit, the button goes, and focus moves to Measures.
3. **Quick picks** (`PicksEditor`; amount and count): label `Quick picks`;
   chips `{5 km}` each with a remove button `Remove {5 km}`; `+ Add` (outline
   sm, label `Add a quick pick`) opens `ConceptField(label: "New quick
   pick", .decimalPad, unit)` with trailing `Done` and `+ Add`; Return
   adds, Esc closes. Errors: `Use a number, like 5.`, `{5} is already a
   quick pick.` Sorted ascending, at most 12 (the add button goes at 12).
   A measured amount's picks are typed and read in its owner's unit at
   that unit's places (07 `units.decimalsFor(unit)`), the chip words
   `formatNumberIn(n, unit, trim: true)` + ` {unit}`; the draft keeps them
   at full precision, so a change of unit re-expresses them exactly, and a
   duplicate is compared at the places shown (the error then reads
   `{5 km} is already a quick pick.`). Vectors (`s1.mjs`): km at 2 places,
   chips `5 km`, `10 km`; the same picks after switching to mi read
   `3.11 mi`, `6.21 mi`.
4. **The kind's own settings** (`KindConfig`):
   - yes or no, **New tracker only**: `Is it something to do, or to stop?`
     `Segmented` `To do` / `To stop` (seeds the default goal: a daily
     streak, or a daily limit of 0; never stored).
   - rating (`RatingEditor`): unlocked, `Lowest` and `Highest` steppers
     (labels `Lowest rating` / `Highest rating`; 0 to 9; the top at least
     one above the bottom and at most 15 above, max 10); locked, a read row
     `From {1} to {5}` · `Fixed once you log`. Then `A word for each
     answer`, the note `Left blank, an answer shows its number.` and one
     field per answer `Answer {n}` (max 20; up to 16 answers).
   - timer: `CategoryEditor` (§10.5.1).
   - notes: unlocked, `How you write it` `Segmented` `A line` · `A page` ·
     `Pick a word`; with Pick a word, `WordsEditor(label: "The words to pick
     from", addLabel: "Add a word", placeholder: first unused of Pasta,
     Curry, Salad, Soup)` (§10.5.2).
   - form: `FieldsEditor` (§10.5.3), with Measures on its number columns,
     a duration column's Unit and each column's Who can see it.
   - workout: `WorkoutEditor` (§10.5.6), never `FieldsEditor` (no
     retyping, renaming, columns of its own or totals).
   - project: `StepsEditor` (§10.5.4) and `ConceptField(label: "Finish by",
     note: "optional", type: date)` → a native `DatePicker(…,
     displayedComponents: .date).datePickerStyle(.compact)` behind an
     optional binding, with a clear button (`DatePicker` has no "none"
     state, so `nil` is a separate `Not set` row/button).
   - game: `GameEditor` (§10.5.5).
   - from another app: New tracker only (`ConnectionDraftFields`, §10.9);
     in settings it is its own section.
   - Books or Films (P10): New tracker only, 14's `LibraryDraftFields`
     (§11.4, 14 §9); in settings nothing here, and From another app is
     14's `LibrarySectionView` (§10.9).

   So a Books or Films tracker's How you log it in settings is the one read
   row `How it's logged` · `Kept in Bookhive` (or `Kept in Popfeed`): no
   lock line, no Unit or precision (`UnitPrecision` draws only for an
   amount, a count or from another app; a library's kind is `books` or
   `films`), no quick picks, nothing of its kind's own.

#### 10.5.1 `CategoryEditor` (timer categories)

- Label `Categories`; a note: `A session can go in one, like Fiction or
  Non-fiction.` (New tracker, and settings while the stored tracker has no
  categories or no entries yet); otherwise in settings the last 7 days'
  split (`categoryRows`: `Last 7 days: Fiction 1h 20m · Non-fiction 40m.`,
  `Nothing logged in the last 7 days.`, `Nothing in a category in the last
  7 days.`), plus, once sessions exist (settings only), ` Renaming one
  keeps past sessions under the old name.`
- An ordered list: per row `ConceptField(label: "Category {n}",
  placeholder: first unused of Fiction, Non-fiction, Practice, Work, else "A
  category")` with its error (`categoryIssues`): `Name it, or remove it.`,
  `{name} is there already.`, `Up to 40 characters.`; and `Remove {name}`
  (bare close) (`RemovableRow`).
  The field takes up to 60 characters (40 + 20) so the `Up to 40
  characters.` error can show; Save cleans the list (`cleanCategories`:
  trimmed, clamped to 40 graphemes / 80 UTF-8 bytes, no blanks, no
  repeats, at most 64). Return on the last non-blank row adds the next.
  Remove → toast `Removed {name}` (info, 6 s) with `Undo` (puts it back at
  its index unless one of that name is back), only for a non-blank row (a
  blank row goes silently).
- `+ Add a category` (outline sm) while fewer than 64, else `That's 64, the
  most a tracker holds.`; beside it, from two on, `Change the order` (§8.3's
  `OrderButton` and `OrderList`, labelled `Categories`): a row is the trimmed
  word, else `Category {k}`, with its error under it.
- Stable row identity while typing (`useStableRowIds` → give each row a
  id held beside the string, `StableRowIDs`).

#### 10.5.2 `WordsEditor` (choice words, column choices)

Label; the words as chips with `Remove {word}`; then `ConceptField(label:
addLabel, placeholder: example, maxLength: 80)` with a trailing `+ Add`
(inert while blank); Return adds (never submits the page); the word is
trimmed and clamped like a category (`addCategory`: 40 graphemes / 80
bytes); errors `{word} is already there.`, `That list is full.` (64).
The placeholder is the first example not already in the list
(case-insensitive). Removing a chip moves focus to the next chip's remove,
else the field.

#### 10.5.3 `FieldsEditor` (a form's columns and totals; a game's score columns)

- A list labelled `Columns` (`Scores` for a game) of sunken cards (radius
  22 = `--r-choice`, padding 12/16/16; on iPad a `surface` card with a 1 pt
  inner `line` ring instead, since sunken barely shows on the canvas), each
  a group named by its heading (h3, `{name}` or `Column {n}` / `Score {n}`):
  - `Remove` (text sm, close icon, label `Remove {name}`) while there is
    more than one, and never for a game's scored column once matches exist;
  - `ConceptField(label: "Name", maxLength: 64, placeholder: Exercise /
    Sets / Reps / Weight by place, or Points)`; a new column's key follows
    its name (`slug`), a stored one keeps its key;
  - `Type`: `SelectMenu(lead: "Type")` `Number`, `Text`, `Choice`,
    `Rating`, `Duration`, `Yes or no`; a stored column with data shows a
    read row `Type` · `{Number}` (and, for a measured one, a read row
    `Measures` · `{Distance}`; for a form's duration column with a unit, a
    read row `Unit` · `{min}`) over one lock line: `Type and what it
    measures are fixed once you log` (measured), `Type, unit and precision
    are fixed once you log` (a form's duration with a unit), else `Type
    and precision are fixed once you log` (`… once you play` for a score;
    `Fixed once you log` for a type without precision). Changing the type
    drops what it measures (only a number measures), and a form's column
    made a duration counts minutes (`min`) unless its unit already names a
    time;
  - a form's number column not locked (D-24): `Measures` as on an amount
    (§10.5 step 2, the same options and note), then, measured, `Unit` as a
    select of that dimension's units in place of both the free-text unit
    and `How precise` (a measured column has no precision of its own; a
    locked measured column shows the `Measures` read row and keeps this
    Unit select, its unit staying open once logged); not measured,
    `Measure as {distance}` under the unit
    when it is one the app knows. Choosing is 05
    `trackerForm.setColumnMeasure(draft, rowId, dimension, unit)`, which
    moves a goal or metric bound to the column, or to a total over it. A
    game's score columns never measure;
  - number: `Unit` (max 16; placeholder `kg` for weight/load/lift, `km` for
    distance, `kcal` for calories, `points` for a score) and `How precise`;
    duration: on a form, `Unit` (a field-look `SelectMenu`, label `Unit`,
    of `min`, `h`, `s`, `DURATION_UNITS`; a stored unit outside them, or
    none, is listed first as itself, `None` when empty) beside `How
    precise`; a game's duration has `How precise` only;
  - rating: `From` / `To` steppers (`Lowest` 0 to 9, `Highest` up to 10);
    once the column holds data, one read row `From` · `{1} to {5}`;
  - choice: `WordsEditor(label: "Choices", addLabel: "Add a choice",
    placeholder: Squat, Bench, Deadlift, Row)`;
  - checkbox `Required` / `A row can't be logged without it.`;
  - last, a form's **Who can see it** (`ColumnWho` over
    `ColumnVisibility`, P8.3, D-26), only when 05
    `trackerForm.columnVisibilityChoice(row, privacy)` offers a choice
    (none in a space, none on an unlisted tracker where spaces don't work;
    vectors below): a radio `ChoiceGroup` legend `Who can see it` of
    outlined `ChoiceCard`s (outlined because they sit in the column's
    sunken card; a card with a title only centres it), titles from
    `COLUMN_VISIBILITY`: `Public`, `Off your profile`, `A private space`;
    the description is `trackerForm.columnChoiceWords(id, chosen)`: Public
    none; Off your profile only while chosen `Kept out of the feed, off
    your profile and out of posts. Its values are still in the public
    record.`; A private space chosen `Kept in your private space. Its name
    and goal stay in the public record. {notEncrypted}`, not chosen
    `{notEncrypted}` alone (so the not-encrypted sentence is beside the
    offer either way). A note under the group (which also describes it)
    joins `Private spaces aren’t available here, so its values can’t be
    logged on this device.` (`COLUMN_UNAVAILABLE_NOTE`, a stored private
    column where spaces don't work) and, for a column holding rows whose
    choice moved, `trackerForm.columnMovedNote(from, to, rows:, name:)`.
    Choosing is `trackerForm.pickColumnVisibility(row, v, privacy)` (back
    to the stored one leaves nothing to save). The `privacy` it reads is
    the form's `{ visibility (the draft's), inSpace, privateOffered
    (spaces work here) }` plus `stored` (the column's own visibility as
    stored, settings only). Vectors (node, `s1.mjs`):
    - public tracker, spaces work: `public`, options Public, Off your
      profile, A private space; unlisted tracker: `unlisted`, options Off
      your profile, A private space (never more visible than its tracker);
      public, no spaces: Public, Off your profile; unlisted, no spaces: no
      choice; stored private, no spaces: Public, Off your profile, A
      private space marked unavailable; in a space: no choice.
    - `columnMovedNote`: into private, 15 rows, Distance `The 15 rows
      already logged keep their Distance in the public record. Editing a
      row moves its Distance to your private space.`; out of private, 1
      row, Heart rate `The row already logged keeps its Heart rate in your
      private space. Editing it puts its Heart rate in the public record.`;
      into private, no count, no name `Rows already logged keep their
      values in the public record. Editing a row moves its value to your
      private space.`; public → off your profile `Rows already logged keep
      their values where they are.`; unknown `Rows already logged keep
      their values where they are until you edit one.`
- `+ Add a column` / `+ Add a score` (outline sm) while under 32.
- **Totals** (forms only): label `Totals`; the note `Add a number column to
  work out a total, like sets times reps.` or `Worked out for each row from
  the number columns: {sets, reps, weight}.`; each total a card (`{name}` /
  `Total {n}`, `Remove`): `Name` (max 40, placeholder `Volume`) and `Worked
  out as` (max 200, placeholder `{key1} * {key2}` or `sets * reps`,
  monospaced-free, no autocorrect) with the error `Use the number columns
  with + - * /, like {sets * reps * weight}.` while the trimmed
  expression is not empty and doesn't parse against the number columns'
  keys (04 §3.8's `DatasetSchema.isValidExpr(_:fieldKeys:)` over
  `numericFieldKeys`; the example is the first three keys joined with
  `" * "`, else `sets * reps`). That sentence is all a bad total shows:
  `RollupParseError`'s message (`Unexpected end of expression`, `Unknown
  field "exercise"`, …) is never drawn, as on the web, where
  `isValidExpr` catches it and gives false. Vectors (Node 22, scratch
  `s09p10/reconcile/f12/rollup-editor.mjs` over `dataset.js#isValidExpr`
  and the JSX's sentence): `sets * reps * weight` with the keys `sets`, `reps`,
  `weight` gives no error; `reps +` and `reps * exercise` give
  `Use the number columns with + - * /, like sets * reps * weight.`;
  `(reps` with the key `reps` alone gives
  `Use the number columns with + - * /, like reps.`; a blank one gives
  no error here (a total with a name and no expression is Save's
  blocker, §10.11). `+ Add a total` only while there is at least one
  number column and fewer than 16 totals.

#### 10.5.4 `StepsEditor` (a project's steps as a draft)

Ordered list labelled `Steps`: per step `ConceptField(label: "Step {n}",
maxLength: 200, placeholder: "Plan it" (first) / "Next step", hint: its
line)` where the line is the linked line (`Linked to Run · 14.1 of 20 km`,
`Linked to another tracker`) or `Done`; a `MoreMenu
(label: "More for {name}")` (`Step {k}` when untitled): `Link to a tracker` /
`Change the link`, `Unlink it` (linked), separated `Remove` (destructive; toast
`Removed {title}` / `Removed
the step`, Undo). Return on the last named step adds one. Then `+ Add a
step` (outline sm), when a tracker has a goal `Add a step linked to a
tracker` (outline sm, plug) → `LinkStepSheet` (§8.3), and from two steps on
`Change the order` (§8.3's `OrderList`, into the draft); linking a blank step
names it from the goal (`Run 20 km a week`). At 100: `That's 100 steps, the most
a project holds.` Save merges with `mergeMilestones` (a stored step keeps
done, doneAt, link, weight and due date; a new blank step is dropped; a
relink drops done; nameless saved steps read `Milestone`), and only what was
changed here goes in: a step's name, link and place changed on another device
stay, one removed there stays gone and one added there stays (00 C-255).

#### 10.5.5 `GameEditor`

1. Unlocked: `SelectMenu(label: "Start from", lead: "Start from")`:
   `Custom`, `Darts: 501`, `Darts: 301`, `Darts: Cricket`, `Darts: Around
   the Clock`, `Racket sports: Tennis`, `Racket sports: Table tennis`,
   `Racket sports: Pickleball`, `Racket sports: Badminton`, `Card / board:
   Rummy`, `Card / board: Cribbage`, `Card / board: Generic points`, `Golf:
   18 holes`, `Golf: 9 holes` (replaces the config with the template's).
2. `Played`: `Segmented` `Against someone` / `On my own` (switching keeps a
   result mode the format allows, else its first); with matches a read row
   `Played` · `Darts cricket, against someone` / `On my own` / `Against
   someone` and the lock `Fixed once you play: {n} match is|matches are
   scored this way.`
3. Cricket: the note `Cricket keeps its own scorecard: 20 down to 15, and
   the bull. Three marks close a number.` Otherwise:
   - `FieldsEditor(noun: "Score", withTotals: false)`;
   - with two or more columns a score can add up (`scoreFieldOptions`:
     type number, rating or duration): `SelectMenu(label: "The score adds
     up", lead: "The score adds up")` of them; once matches exist (and the
     scored column is a stored one, and there is more than one column) a
     read row `The score adds up` · `{column}` with the lock `Fixed once
     you play: {n} match is|matches are scored with it.`, and that column
     loses its `Remove`;
   - `Who wins` (only with at least one such column): `Highest score` /
     `Lowest score`. Editing the columns keeps the scored key while it
     survives, else re-points `scoring` at the first number-like
     (non-toggle) column (`{aggregation: "sum", direction: "high", …,
     key}`).
4. `Who decides the result`: `The scores` / `I pick it` / `No result` (on
   my own: `I pick it` / `No result`); with matches the note `Past results
   stay as they were recorded.`

#### 10.5.6 `WorkoutEditor` (a workout's columns, their units and who sees them, and Routes; new at `ddecb23`)

A workout (D-28, P8.5) is a form whose columns are the known workout fields
(09 `workout.WORKOUT_FIELDS`), with fixed keys, types and words: each one
its sport offers is turned on or off here, never retyped or renamed, and it
takes no columns of its own and no totals (its figures are metrics). New
tracker's Details, its one page and a tracker's settings share it. No
artboard: built from `CheckboxList` and `Checkbox` (as the check-ins are)
and §10.5.3's sunken cards.

1. **Columns**: a checkbox list legend `Columns`, one row per column the
   sport offers, plus one it doesn't that is on or stored (a swim's stored
   cadence, so it can be turned off and stays listed once off; 05
   `trackerForm.workoutColumnChoices(draft, storedKeys:)`, settings passing
   the stored keys; another client's own columns are not listed and ride
   through a Save), in the fixed order, the label the column's fixed word
   and, trailing,
   the unit its owner reads (none for Moving time, typed as a clock).
   Toggling is `trackerForm.setWorkoutColumn(draft, key, on, create:,
   storedVisibility:, storedFields:, locks:)`: in New tracker turning one
   off takes the default metrics it breaks with it and on again brings
   them back; in settings a stored column turned back on is its stored
   self again (`storedFields`), and one turned off is removed on Save,
   which asks first and says what stops counting (§10.11). Vectors (node,
   `s2.mjs`, metric; `(off)` = offered but off when the sport is picked):
   - Run: `Distance · km`, `Moving time`, `Elevation gain · m`, `Average
     heart rate · bpm`, `Maximum heart rate (off) · bpm`, `Cadence (off) ·
     spm`, `Calories (off) · kcal`;
   - Ride: as Run but `Cadence · rpm` on;
   - Swim: `Distance · m`, `Moving time`, `Elevation gain (off) · m`,
     `Average heart rate (off) · bpm`, `Maximum heart rate (off) · bpm`,
     `Calories (off) · kcal` (no cadence);
   - Walk: Distance and Moving time on, the rest off (`Cadence (off) ·
     spm`); Hike: Distance, Moving time and Elevation gain on; Row:
     `Distance · m`, Moving time and Average heart rate on.
   - Imperial: `mi` for Run, Ride, Walk, Hike; `yd` for Swim and Row;
     elevation `ft`.
   With every column off, Save and Next are held: `Pick a column to save` /
   `Pick a column to continue` (`settingsBlocker`, `stepBlocker('details')`,
   `createBlocker`).
2. **Each column's card** (a list after the checkboxes, one sunken card per
   column that is on and offers a Unit or a Who can see it, headed by its
   word, h3): settings only, a measured column (Distance, Elevation gain)
   first takes its owner's **Unit**: the label `Unit` over a field-look
   `SelectMenu` of the sport's unit in each system (km and mi; a swim's or
   a row's m and yd; m and ft), a pinned unit outside them listed first;
   picking the unit the sport reads on the owner's system writes no pin
   (`setColumnMeasure(draft, rowId, dimension, pick)`). It stays open once
   logged (a pin reads only for its owner, D-25). Then the column's `Who
   can see it`, as a form's (§10.5.3, `ColumnWho`). The list's
   accessibility label names what the cards hold: `Each column’s unit and
   who can see it`, `Each column’s unit` or `Who can see each column`. New
   tracker has no Unit here (the units start on the owner's system,
   `pickSport`).
3. **Routes** (P8.6, settings only, never on a tracker in a space, never in
   New tracker; `RoutesChoice` over 05 `trackerForm.routeChoice(draft,
   privacy, stored:)`): a radio `ChoiceGroup` legend `Routes` of
   `ChoiceCard`s (not outlined; a title-only card centres it): `Off`;
   `Public` / `Routes are public for good once saved. The first and last
   500 m are cut off before saving.` (`routePublicWords`, the trim in the
   reader's units: `0.3 mi` on imperial); and, where spaces work (or when
   stored private), `A private space` / `Kept in your private space.
   {notEncrypted}` (`ROUTE_PRIVATE_WORDS` + `SpaceCopy.notEncrypted`).
   Choosing is `trackerForm.setRoutes(draft, v)`. A note under it (which
   also describes the group) joins `Private spaces aren’t available here,
   so no route is saved on this device.` (`ROUTES_UNAVAILABLE_NOTE`, stored
   private where spaces don't work) and `trackerForm.routesMovedNote(stored
   ?? "off", value, routed: routedCount)`: once routes are saved, `Routes
   already saved stay in the public record.` (from Public) or `Routes
   already saved stay in your private space.` (from A private space),
   nothing otherwise. A change applies to workouts written from then on,
   so it is never fixed once you log. Vectors (`s2.mjs`): off with spaces →
   value `off`, Off, Public, A private space; no spaces → Off, Public;
   stored private, no spaces → value `private`, `unavailable`, the private
   card still listed; in a space → no control; `routesMovedNote` public →
   private with 5 routed `Routes already saved stay in the public
   record.`, private → off with 2 `Routes already saved stay in your
   private space.`, off → public with 3 `""`, public → off with 0 `""`.

A Save that makes routes private where your private space isn't made yet
makes it first (§10.11, `readyPrivateSpace`).

### 10.6 Goal (`GoalSection`, `GoalFields.jsx`, `useGoalForm`, `utils/goalForm.js`)

`SectionBlock(title: "Goal", meta: "Optional")`; absent for a project (at
`…/edit/goal` a project says `A project's goal is to finish its steps, so
it needs no other. Change them under Steps.`).

- A radio `ChoiceGroup` (legend `Goal`, hidden) of the goal kinds the input
  allows (`goalKindsFor`): `No goal` / `Just keep a record`; `Do it often`
  / `A streak: every day, or 3 times a week`; `Reach an amount` / `Add it up
  to a target`; `Stay in a range` / `Like 7 to 9 hours of sleep`; `Stay
  under a limit` / `Like fewer than 2 coffees a day`. The chosen card's
  description becomes the goal in one line (`goalLineFor`, e.g. `20 km a
  week, in total`) and its parameters open inside it. For a form with no
  number column, the measured kinds are disabled with `Add a number column
  to measure`. Picking another kind starts it on sensible figures
  (`startGoal` → `defaultGoal(type, shape) ?? {type}`; figures are stored
  scaled at the tracker's precision): reach: a sum of 10 a week for an
  amount, 8 a day for a count, 5 a week for a yes/no, 5 h (18000 s) a week
  for time, a count of 10 for a list or a game, none for a rating (the card
  starts bare); range 1 to 10 (none for a rating); limit 2 a day, **0 a
  day for any yes/no**, 1 h (3600 s) a day for time (none for a rating);
  streak daily, weekly for a form or a game. A form's goal binds its first
  `bindingOptions` entry: a row count of 10, or a summed 10 a week on a
  field/total, a range 1 to 10, a limit of 10 a day (nothing when there is
  nothing to bind); a measured column's 10 is 10 of its owner's unit (the
  figure written through 07 `figures.displayToRecord`). A **workout's**
  Reach starts on its sport's weekly distance (05
  `trackerForm.defaultGoal("reach", shape)`; vectors `s2.mjs`, metric: Run,
  Walk, Hike `20 km a week, in total`, Ride `100 km a week, in total`, Swim
  `5,000 m a week, in total`, Row `20,000 m a week, in total`; imperial:
  `12 mi`, `60 mi`, `5,000 yd`, `20,000 yd`); bound to its moving time
  (`isMovingField`), Reach starts on 5 h a week summed (`5h a week, in
  total`), Range on 30 min to 1 h (`30m to 1h`), Limit on 1 h a day
  (`Under 1h a day`). Binding a form's goal (any form's, a workout's or
  not) to a column that reads another way (a time, another unit or
  places, a count to a figure; `readsAs`) starts it over on that column's
  own figures (`startOn`: a workout's weekly distance and moving-time
  starts above, any other column 10 of it), so no figure is re-read in the
  wrong unit; a column that reads alike (Average to Maximum heart rate)
  keeps the goal's figures and only moves its `basis` and `key`.
- **Streak**: `ConceptStepper(label: "How many times", 1…99, unit:
  "time"/"times", less: "1 time fewer", more: "1 time more")` and
  `Segmented(label: "Every")` `a day` · `a week` · `a month`.
- **Reach**: a form's `SelectMenu(label: "Goal on", lead: "Goal on")`
  (`Row count`, a workout's count in its sport's plural, capitalised:
  `Runs`, `Rides`, …; each number column; each total; `Choose one`
  while unbound; the words were `What it measures` / `Measures` before
  `ddecb23`; vectors `s2.mjs`, Run: `Runs`, `Distance`, `Moving time`,
  `Elevation gain`, `Average heart rate`; Ride adds `Cadence`; Swim
  `Swims`, `Distance`, `Moving time`; Range and Limit have no count); the
  amount: time as two steppers `Hours` (0 up to its period's most,
  `TIME_HOURS`: a reach summed over `a day` 24, `a week` 168, `a month`
  744, `in all` 9,999, an averaged reach 168; a limit by its `Each`, `a
  day` 24, `a week` 168, `a month` 744; unit
  `h`, `1 hour less`/`1 hour more`) and `Minutes` (0 to 55 by 5, unit `m`,
  `5 minutes less`/`5 minutes more`); a workout's moving time the same
  pair, labelled `{The amount to reach}, hours` / `…, minutes`, the hours
  up to 999 (`MOVING_HOURS`); else `ConceptStepper(label: "The amount
  to reach", step: 1 or 0.5, unit, nudge labels "{1 km} less"/"{1 km} more"
  with the unit singular for one)`; a measured figure (an amount, or a
  measured column; 04 `goalForm.goalContext(…, spec:)` sets `measured`)
  is typed in its owner's unit with that context's step and places and
  printed `formatNumberIn(v, unit, trim: true)` (`measuredStepper`;
  vector `s2.mjs`: a run's Distance and a measured amount both step 0.1 at
  2 places, `km`, scale 3). The unit is 04's `GoalFormModel.goalUnit(ctx,
  n)`: beside a 1 a count's noun and what a source counts go in one (`1 run`,
  `1 post`), and a unit someone typed stays as they typed it
  (`GoalStepper.unit(for:)`; the nudges keep the plural they make their own
  singular from). A count's is the tracker's own noun
  (04's `goalText.countNouns`): `notes` (a
  journal), `picks` (a choice list), `entries` (a composer, a number
  tracker), `matches` (a game), `rows` (a form), a workout's sport's
  (`runs`, `swims`). Then for a sum `Segmented(label: "Over")` `a day` ·
  `a week` · `a month` · `in all` (every tracker, a time tracker too: its
  hours in all build over time); for an average `Segmented(label:
  "Averaged over")` `each week` · `each month` · `in all` (selected:
  `month` or `all` as stored, else `week`); and, when the input allows
  several, `Segmented(label: "Counting")` `in total` · `on average` ·
  `latest one`. The pace line `That is {2.9 km} a day.` under a periodic
  sum, never on a moving time. Count goal line: `10 runs in all`. Then,
  when the goal builds over time (04's `GoalFormModel.builds(_:_:)`, the
  port of `formBuilds`, §2.9, over `GoalPace.buildsOverTime`, §2.21: a
  total in all, a count of entries, rows or matches, a latest reading; not
  an average, a total per period, a per-day reading unless it comes down,
  nor a workout's moving time), **the plan** (below): Counts, By when and
  Checkpoints, inside the Reach card. The card's line ends with the plan's
  span (05's `goalLineFor`: `24 books in all by Dec 31` and `30 notes in
  all by Dec 31`, check-goal-pace.mjs group "the goal’s words end with its
  date", line 382; counting from 1 Jan, `24 books from Jan 1 to Dec 31`,
  the span its group at line 469 asserts on the Goal row, and
  `goalLineFor` gives the same, scratch `12v/v/span.mjs`).
- **Range**: binding; `From` (`The lowest`) and `To` (`The highest`)
  steppers (step 0.5 with decimals, else 1; a rating's bounds; a measured
  figure at its context's step and places); a workout's moving time in
  minutes (step 5, unit `min`, 0 to 59,940, `5 min less`/`5 min more`).
- **Limit**: binding; `The most` (as the amount, a moving time as the
  hours and minutes pair); `Each`: `a day` · `a week` · `a month`.
- `GoalFormViewModel` (the app's port of `useGoalForm`, §1.1's
  `GoalFormModel` by its 00 §5 name, so it never shadows 04's TrackerKit
  `GoalFormModel`, C-25; it binds TrackerKit's `GoalFormState`, §13,
  which holds the form's reducer and the `GoalFields.jsx` helpers this
  section names, `startGoal`, `startOn`, `readsAs`, `TIME_HOURS`,
  `MOVING_HOURS` and `measuredStepper` with `fmt` and `nudges`; 04's
  `GoalForm.swift` holds none of them, 04 §2.9):
  every edit emits a **complete**
  `#goal`; the form re-initialises only when the kind, the binding or the
  scale changes (or a measured goal's unit); its first emit after mount is
  a normalisation, not an edit (settings take it as the baseline so opening
  the page is never "unsaved"). A measured figure left as it was read keeps
  its stored value (04 `goalForm.goalFromForm(form, ctx, goal)`, the goal
  it was read from as the third argument), so a pin never nudges it; a
  checkpoint's figure likewise (check-goal-pace.mjs group "a measured goal:
  a checkpoint kept as read", line 351: 123456789 stored stays; 100 typed
  in miles is stored 160934400, metres at scale 3, 160,934.4 m).
  `GoalFields(draft:, goal:, onChange:, onNormalize:, legend: "Goal",
  hideLegend: true, entries: nil,
  addCheckpoint: nil)`: settings pass the tracker's own entries (a new
  checkpoint starts from where the goal stands) and the one-shot add
  request (§10.1); New tracker passes neither (§11.5).
- Under the section in settings, how the stored goal has gone
  (`goalPeriods(t, entries, goal, 4)`), not after the goal changed and not
  for an all-time total: `Met {3} of the last {4} {weeks}.`, or `Met
  today.` / `Not met yesterday.` / `Met this week.` / `Not met last week.`
  (this/last day, week, month, year).

##### The plan: Counts, By when, Checkpoints (`GoalPlanFields.jsx`; P9.2, P9.3, D-30)

No artboard (spec §6 "Pace toward a goal"; the preview's `--variant pace`
with `settings:Books/goal`). `GoalPlanFields(form:, ctx:, look:, figure:,
current:, addOnOpen:)` (`Tracker/Screens/TrackerSettings/GoalPlanFields.swift`)
is drawn inside the chosen Reach `ChoiceCard`, after the amount, Over and
Counting, only while the goal builds over time (above). Every edit goes
through the goal form's `set` (`GoalFormState`, §13), and 04's
`GoalFormModel.goalFrom(_:_:prev:)` (§2.9) stores the checkpoints ordered
toward the target, drops a blank one, clamps a name (60 characters, 300
bytes) and keeps the plan's start. `start()` below is the form's
`startDate`, else `""` when the goal as read had a plan (`planned`), else
today: the plan starts the first time a goal with none gets a date or a
checkpoint, and a goal that had one keeps its start.

1. **Counts**, only when 04's `GoalFormModel.canCountFrom(_:_:)` (a total
   in all or a count that builds; never a latest reading):
   `FieldLabel("Counts")` over `Segmented(kind: .radio, label: "Counts",
   surface: .sunken)` `Everything` · `From a date` (`COUNTS`: `all`,
   `start`; `From a date` is selected only when `countFrom == "start"`).
   `From a date` sets `countFrom: "start"` and `startDate` (the form's,
   else today); `Everything` sets `countFrom: "all"` and keeps the start.
   While it is `From a date`: `ConceptField(label: "From", type: date)` → a
   compact `DatePicker` up to today, bound to `startDate`; clearing does
   nothing on the web (an empty value is ignored), so it has no clear
   button. On the web since 2027-01-01 there is a third choice between
   the two, `This year` (`year`): from 1 January to reach by 31 December,
   with neither From nor By when drawn (web plan P9.4). Not carried (00,
   I-151): the app's Counts is the two described here.
2. **By when**: `ConceptField(label: "By when", note: "optional", type:
   date)` → a compact `DatePicker` from the plan's first day (04's
   `GoalFormModel.startDay(_:now:)`: the form's start, else today for a
   goal with no plan, else none, a plan from before starts were stamped),
   behind an optional binding with a clear button, as §10.5's `Finish by`.
   Its hint is `That date has gone by.` while the date is before today. A
   day writes `{deadline, startDate: start()}`; clearing writes `{deadline:
   ""}` and leaves the checkpoints' dates as they are.
3. **Checkpoints**: `FieldLabel("Checkpoints", note: "optional")`, then,
   while there are any, a list of cards in the form's order (the web's
   `ol` labelled by that heading: a container labelled `Checkpoints`),
   each §10.5.3's card (radius 22, padding 12/16/16, gap 12) drawn as
   **`surface` with a 1 pt inner `line` ring at every size** (the web's
   `.onCard`: the chosen ChoiceCard is sunken already), an accessibility
   container labelled by its title with its amount error as its hint:
   - the head (min height 44, the title and Remove apart): the title, the
     trimmed name else `Checkpoint {n}` (15/20 heavy, `--fs-row-sm`,
     wrapping anywhere; a heading), and `Remove` (text sm, close icon 16,
     accessibility label `Remove {title}`);
   - the amount: `ConceptStepper(label: "{title}, the amount", value:
     Number(row.value) || 0, step:, decimals:, min:, max:, unit:, format:,
     lessLabel:, moreLabel:)`, all from `look` (below); a change writes
     `value: String(v)`;
   - under it the amount's error (`FieldMessages(error:)`): `past` → `Make
     it less than {24 books}.` (`more` coming down); `order` → `Make it
     more than {12 books}, the checkpoint dated before it.` (`less` coming
     down), the figures through `figure` (below);
   - `ConceptField(label: "Date", note: "optional", type: date)`: a compact
     `DatePicker` from the plan's first day to By when (either end open
     when unset), optional with a clear button; its error `late` → `Make
     it on or before {Dec 31}.` (By when), `early` → `Make it on or after
     {Dec 17}.` (the plan's first day), the days through 04's
     `GoalPace.dayText` (the year added when it isn't this year). Setting
     a date also writes `startDate: start()`;
   - `ConceptField(label: "Name", note: "optional", maxLength: 60, prompt:
     {example})`, autocorrection off; the example (below) only while the
     name is empty.
   The marks are 04's `GoalFormModel.checkpointIssues(_:_:now:)` (04
   §2.9, §3.5; the JS's `{ detail: true }`, `GoalPlanFields.jsx` line
   127): one `GoalPace.CheckpointIssue` per row, its `issue` (`past`,
   `late`, `early`, `order` or `""`) and, with `order`, its `prior`, the
   figure `order`'s error prints. It takes no `detail:`; the plain list
   is `.map(\.issue)`.
4. **Add**: while fewer than 12 (`GoalPace.maxCheckpoints`), `Add a
   checkpoint` (outline sm, plus icon 16) appends 04's
   `GoalFormModel.nextCheckpoint(_:_:decimals: look.decimals ?? 0,
   current:)` (halfway on from the last checkpoint, else from `current`,
   else from nothing) with `startDate: start()`, scrolls the new card into
   view and focuses its amount. At 12 the button gives way to the note
   `That’s 12, the most a goal holds.`
5. **Remove** drops the row, moves focus to the Remove of the card now at
   that place, else the one before it, else Add, and toasts `Removed
   {name}` (the trimmed name, else `Checkpoint {i+1}`; `.info`, ttl 6,
   `ToastAction(label: "Undo", perform:)`). A second Remove dismisses the
   first Undo, and leaving the form dismisses it. Undo's `perform` puts
   the row back at `min(i, count)` unless 12 are there already (then
   nothing), and focuses its amount.
6. **Opened with one added** (§10.1's `addCheckpoint` request): once the
   form has taken its first, normalising emit, the next run-loop turn adds
   one as Add does and then consumes the request, so it adds exactly once.

What the plan reads (`GoalFormState`, §13, ported from `GoalFields.jsx`'s
module-private `planLook`, `currentFigure` and `GoalPlanFields.jsx`'s
`nameExample`):

- `look`, the checkpoint stepper, shares the goal amount's: a time tracker
  types hours (step 1, `fmt`, unit `h`, 0 to 9,999, `1 hour less` / `1
  hour more`, its target the hours plus the minutes over 60) and `figure`
  prints 04's `formatDurationPadded` of the hours in seconds (`100h
  30m`); any other: its unit is `goalUnit`'s, in one beside a 1; a measured figure takes `measuredStepper` (its step,
  places and `formatNumberIn(…, trim: true)`), else step 1 for a count or
  scale 0 and 0.5 otherwise with `fmt`; min 0, max the rating's highest;
  `down` for a reading coming down (never a count); the nudges of
  §10.6's amount; `figure` is `{format(v)} {unit}` (`24 books`, `75 kg`,
  a rating's `4`).
- `current`, where a new checkpoint starts: the goal's status `current`
  (04's `deriveGoalStatus`) over the tracker's own entries, a time
  tracker's in hours, a measured one in its owner's unit; nil without
  entries (New tracker, §11.5) or a reading.
- The example name, by how far along the checkpoint is from `current`
  (else, coming down, 1.1 × the target, else 0) to the target: 0.85 or more
  `The last stretch`, 0.65 or more `Three quarters`, 0.4 to 0.6 `Halfway`,
  else none; none when the span is 0 or another checkpoint already has it
  (any case).

Vectors (Node 22, `TZ=Europe/London`, en-US, `now` 2026-12-17 noon UTC;
the JSX's own source extracted and run, `12a/plan-vectors.mjs`):

| Input | Output |
|---|---|
| `look`, books (amount, scale 0, `books`) | step 1, `1 book less` / `1 book more`, `figure(24)` `24 books` |
| `look`, weight (scale 1, `kg`, coming down to 75) | step 0.5, `0.5 kg less`, `down`, `75 kg` |
| `look`, a journal's count of 40 / a game's of 20 | `notes`, `1 note less`, `40 notes`; `matches`, `1 match less`, `20 matches` |
| `look`, time, 100 h 30 min in all | max 9,999, target 100.5, `100h 30m` |
| `look`, a measured distance (metric) | step 0.1, 2 places, `0.1 km less`, `format(12.345)` `12.35`, `400 km` |
| `look`, a rating 1 to 5, target 4 | no unit, `1 less`, max 5, `4` |
| marks on 24 books by Dec 31 from Jan 1: 24; 10 on 2 Jan 2027; 12 on 1 Jun; 10 on 1 Aug | `Make it less than 24 books.`; `Make it on or before Dec 31.`; none; `Make it more than 12 books, the checkpoint dated before it.` |
| a new plan (no start) with a date before today | `Make it on or after Dec 17.` |
| weight coming down to 75, from 1 Oct: 74; 81 on 1 Dec after 80 on 1 Nov | `Make it more than 75 kg.`; `Make it less than 80 kg, the checkpoint dated before it.` |
| time, 100 h 30 min, a checkpoint at 100.5 | `Make it less than 100h 30m.` |
| example, 0 to 24: 9, 12, 14.4, 15, 15.6, 20, 20.4, 24 | none, `Halfway`, `Halfway`, none, `Three quarters`, `Three quarters`, `The last stretch`, `The last stretch` |
| example, 19.5 from 15 to 24; 12 with `HALFWAY` taken; coming down 77 to 70 at 73.5; 80 to 70 at 75 and 72; a span of 0 | `Halfway`; none; `Halfway`; `Halfway`, `Three quarters`; none |
| `current`, books with 15 logged; then Add | 15; `20` |
| `current` with no entries (New tracker); then Add | nil; `12` |
| `current`, a time tracker with 302,400 s; a measured 123,456,789 m in km | 84; 123.456789 |
| `TIME_HOURS` (the Hours stepper's most, §10.6) | sum a day 24, a week 168, a month 744, in all or unset 9,999; averaged 168; limit each day 24, week 168, month 744, unset 168 |
| `goalUnit(ctx, 2)` / `(ctx, 1)`, a count | note `notes` / `note`, composer `entries` / `entry`, choice `picks` / `pick`, game `matches` / `match`, form `rows` / `row`, a run's `runs` / `run` |
| `goalUnit(ctx, 2)` / `(ctx, 1)`, an amount | counted from posts `posts` / `post`; a typed `glasses` `glasses` / `glasses` |

The form's own functions are 04's and its benches hold them:
check-goal-pace.mjs group "the goal form: a date and checkpoints round
trip" (line 310: the rows `[10, 2026-06-30, ""]`, `[20, "", Almost
there]`; ordered on save, a blank dropped, a name clamped to 60; a weekly
total keeps none; coming down `[80, 78, 74]`; a count floors 10.7 to 10;
the marks `past, late, "", ""`, `early`, `order` with `prior` 12; Add
`12`, `18`, `75`), check-tracker-form.mjs group "goal form: a time
tracker’s checkpoints in hours (D-30)" (line 2066: 90,000 s and 180,000 s
read `25` and `50`; `37.5` typed is 135,000 s; Add `75` from 50 and `92`
from 84; a week's hours offer no plan, and a new time goal starts weekly)
and "goal form: counting from the start (countFrom, D-30)" (line 2085: a
latest reading builds but can't count from a date; `Everything` drops
`countFrom` and keeps the start; a new total from 17 Dec stores
`2026-12-17T12:00:00.000Z`; the first day `2026-03-01`, `""` for a plan
from before, today for a new one).

#### 10.6.1 Metrics (`MetricsSection.jsx`, `MetricsEditor.jsx`; 07 `metricForm`, `trackerMetrics`; new at `ddecb23`)

A tracker's metrics (D-26, P8.2): the figures it works out from its own
entries, each with an optional target, at most 8. Settings only (New
tracker has no Metrics section; a workout starts with its sport's default
metrics, §11.3). No artboard: built from `ConceptDisclosure`, the fields,
`SelectMenu`, `Segmented`, `ConceptStepper` and the neighbouring sections'
patterns (a row per item with Move up and Move down and a spoken line
saying where it went, as an area's Edit, §3.5; Remove with Undo; the amount
as §10.6 draws it).

`SectionBlock(title: "Metrics", meta: "Optional")` after Goal, offered as
§10.1 says, over `MetricsEditor(metrics: draft.metrics, spec: the tracker
as Save would leave it (its columns, totals and categories as edited),
entries: its own)`. The editor emits only the owner's edits, never on
opening, so a page holding metrics opens clean; nothing unsaved lives in a
row, the list and which rows are open live in the editor, the edits in the
page's draft until its one Save (§10.11). The reading under a row uses a
minute clock (`useMinute`). Every figure here is the owner's: each 07
`MetricForm` call that prints or converts takes `system:
store.unitsViewer.system` (C-165; `addMetric` alone takes
`viewer:`), and the rows are 01's `MetricDef`s (C-166), so an edit
that changes nothing (the web's `next === cur[i]` after `editMetric`) is
`==` natively and emits nothing.

- **The list** (ordered, accessibility label `Metrics`), one row per metric:
  a `ConceptDisclosure` whose title is its name (the label, else 07
  `trackerMetrics.suggestedLabel(spec, metric)`) and whose meta is 07
  `metricForm.metricRowMeta(spec, entries, metric, now:)`: its reading now,
  the period left out when the name says it, `Nothing yet` with no
  entries, or what is wrong with it (`metricProblemWords`); then two bare
  icon buttons `Move {name} up` and `Move {name} down` (inert at the ends,
  the web's `aria-disabled`, so they stay in the focus order). A move keeps
  focus on the pressed
  button and announces `{name} moved to {j+1} of {n}.` (a polite status).
  The row's settings open **after** its two buttons (the web draws them
  outside the disclosure's own slot so reading and Tab order is the row,
  its buttons, its settings; the disclosure names them as its controls).
  Vectors (node, `s3.mjs`, `--variant metrics`, 18 Oct 2026 20:20,
  metric): Run `This month` · `47.6 km`, `Longest day` · `10.0 km all
  time`; Strength `This week’s volume` · `6,625 kg`, `Heaviest` ·
  `107.5 kg all time`; Reading `Fiction this week` · `2h 37m`; Ride `This
  week’s distance` · `57.50 km`, `Longest ride` · `44.30 km all time`,
  `Speed` · `22.5 km/h all time`, `Pace` · `2:35 /km this month`. The
  problem words (`s1.mjs`): `Its column is gone`, `A column it reads is
  gone`, `Its total is gone`, `Its category is gone`, `It counts something
  this tracker doesn’t have`, `This tracker doesn’t take metrics`, `This
  app can’t read it`, `A temperature doesn’t add up`.
- **An open row** (a group named by the metric's name):
  1. `ConceptField(label: "Name", placeholder: suggestedLabel)`
     (07 `metricForm.METRIC_LABEL_MAX` 64; a name that follows its choices,
     `labelFollows`, changes with them: `This month’s total` → `This
     week’s total` when Over goes to a week, a typed `Mine` stays; `s4.mjs`).
  2. Outline `SelectMenu`s, each named by its visible lead: `What it counts`
     (07 `trackerMetrics.metricOptions(spec)`; `s3.mjs`: Run `The amount`,
     `Days logged`; Strength `Sets`, `Reps`, `Weight`, `Volume`, `Rows`;
     Reading `Time`, `Sessions`; Ride `Distance`, `Moving time`, `Rows`,
     `Pace`, `Speed`); `Category` (a time tracker's that takes one, while
     it has categories or one is chosen: `Any category` then each
     category); `How` (`Total`, `Average`, `Most`, `Least`, `Latest`,
     only those the figure takes; no How for a count or a ratio); `Over`
     (`Today`, `This week`, `This month`, `This year`, `All time`). A
     current value that isn't offered (a column that is gone, a period this
     app can't read, a How the figure doesn't take) is listed first,
     disabled, named by what is wrong (or `Choose one`, or the How's own
     word, or `Count`), so choosing any other repairs it. Every change is
     07 `metricForm.editMetric(spec, metric, change)` (`option:`,
     `choice:`, `aggregation:`, `period:`, `label:`).
  3. On a form whose columns say who sees them (P8.3), one reading line
     (a note) after the selects: 07 `metricForm.metricPrivacyLine(spec,
     metric, name)`; a metric is as private as its most private input and
     is never hidden on its own. Vectors (`s3.mjs`, `--variant
     private-fields`, spaces on): `This week’s volume uses Sets, Reps and
     Weight, and all three are public.`, `Heaviest uses Weight, which is
     public.`, `Speed uses Distance and Moving time, and both are
     public.`, `Average heart rate uses Heart rate, which is private. Its
     name and target stay in the public record.`, `Calories this week uses
     Calories, which is off your profile.`
  4. **Target** (only while the metric is not broken and its figure takes
     one; 07 `metricForm.targetOf(spec, metric)`): the label `Target` over
     a radio `Segmented` (sunken) `No target` · `At least` · `At most`.
     From `No target`, picking a direction is `startTarget(spec, entries,
     metric, direction, now:)` (it starts on a figure from the entries:
     Ride's Longest ride `At least` starts on its best, 44.3 km, stored
     44300000; `s4.mjs`); another direction or `No target` is `setMetricTarget`. Then
     the amount, as the target's spec kind says:
     - duration: a group labelled `Amount` of `Hours` (min 1 while the
       minutes are 0, else 0; max 24 over a day, 168 over a week, else
       9999; unit `h`; `1 hour less`/`1 hour more`) and `Minutes` (0 to 55
       by 5, min 5 while the hours are 0; unit `m`; `5 minutes less`/`5
       minutes more`), so a time target is never nothing;
     - pace: a fieldset whose legend is `Pace per {km|mi|100 m|500 m…}`
       with `Minutes` (min 1 while the seconds are 0; unit `m`; `1 minute
       less`/`1 minute more`) and `Seconds` (0 to 55 by 5, min 5 while the
       minutes are 0; unit `s`; `5 seconds less`/`5 seconds more`); Ride's
       Pace target reads `2:30` (`s4.mjs`), and `5:00` stores 300000 at
       scale 6;
     - anything else (a count, a measured figure, a speed, a plain ratio,
       the tracker's own number): one `ConceptStepper(label: "Amount")` at
       the spec's step and places (a count step 1 at 0 places), a measured
       figure or a speed printed `formatNumberIn(v, unit, trim: true)`
       (`measuredStepper`), no floor for a signed figure (a temperature, an
       elevation), else a floor of one step; the nudges as §10.6's (`{0.1
       km} less`). Ride's `This week’s distance` reads `60` km (step 0.1, 2
       places), `Speed` `25` km/h (step 0.1, 1 place; `s4.mjs`).
  5. `Remove` (text small, close icon, label `Remove {name}`) →
     `removeMetric`; focus goes to the row now at that index, else `+ Add
     a metric`; toast `Removed {name}` (info, 6 s) with `Undo`
     (`restoreMetric`, back at its place).
- **Add**: at 8 the note `That’s 8, the most a tracker holds.`; otherwise,
  while `metricOptions` has any, `+ Add a metric` (outline small, plus
  icon) → 07 `metricForm.addMetric(spec, metrics, entries:, now:)`: the
  first option, a total this week, its suggested name and a key unique
  among the others, taking the next period (then the next option) when
  that would repeat the head's or the row's figure or a metric already in
  the list (one fact, one place). The new row opens and its first field
  takes focus. Vectors (`s3.mjs`, `s4.mjs`): Run (holding This month and
  Longest day) adds `This year’s total`; Strength adds `This week’s
  sets`; Reading `This month’s time`; Ride `This month’s distance`; Water
  `This week’s total`; eight presses on an empty Strength give `This
  week’s sets`, `This month’s sets`, `This year’s sets`, `Total sets`,
  `Today’s sets`, `This week’s reps`, `This month’s reps`, `This year’s
  reps`, and the ninth is nil.
- A metric that reads a column, total or category the draft removes stays
  in the list (never dropped silently): its row says what is wrong. When
  a column or a total goes, Save asks first and the sheet names the
  metrics that stop counting (§10.11). A time tracker's category removed
  asks nothing: `removedParts` still lists the metric (vector, node,
  scratch `x2.mjs`, `--variant metrics`: Reading without `Fiction` →
  `{ columns: [], totals: [], metrics: ["Fiction this week"] }`), but the
  removal sheet and the leave sheet's ` Saving removes …` key on columns
  and totals only, so the row's `Its category is gone` is all that says
  it (the web's behaviour; port it as is).

### 10.7 Check-ins (`CheckinsSection`, `WhoFields#CheckinChoice`)

`SectionBlock(title: "Check-ins")` with the legend `Ask me in`. On the whole
page a connected tracker has no Check-ins section (From another app says
why); its own `…/edit/checkins` still answers. A Books or Films tracker is
connected, so the same holds; its From another app (14's
`LibrarySectionView`) says nothing about check-ins, so on its whole page
nothing says why (the web at `7ad3c23`), and `…/edit/checkins` shows the
connected line below.

- Blocked (shown instead of choices): in a space `Check-ins are public
  records, so a tracker in a space can't be in one. Log it yourself from
  Trackers.`; connected `It logs itself from another app, so a check-in has
  nothing to ask.`; archived `It's archived, so no check-in asks about it.
  Unarchive it to be asked again.`
- No check-ins: `You have no check-ins yet, so you log it yourself from
  Trackers. You can add it to one later.`
- Else a checkbox list: one row per check-in, title `{Name} check-in`
  (`Check-in`), the trailing words (`checkinWhen` with this device's
  settings): `20:30`, `07:00 · 12:30`, `Times not set here`, `{Twice}
  between 10:00 and 20:00`, `{Once} a day`, `{Twice} a week`, `When you
  start it`, `Paused`; then `Not in a check-in` / `Log it yourself from
  Trackers` (ticked when none is; unticking it brings back the last choice).
- Save flips membership with `store.toggleCheckinTracker(id, uri)` for each
  changed check-in (D10's "Leave both off to log it yourself." is the
  artboard's line; the build uses the `Not in a check-in` row instead).

### 10.8 Sharing (`SharingSection.jsx`, `WhoFields#VisibilityChoice/EngagementChoice/SpaceVisibility`)

In a space: a read row `Who can see it` · `A private space: {group name |
just you}` (`A private space` when unknown), `PrivacyNote(kind: .space)`
`Only members can ask for it, and it can't be moved out.` + the
not-encrypted sentence, and the note `A tracker in a space never posts to
Bluesky, and it can't be liked or replied to, so nothing here leaves the
space.` Nothing else.

Otherwise:

1. **Who can see it** (`VisibilityChoice`, no Default badge here): radio
   `ChoiceCard`s `Public` / `On your profile and in the feed. Like a Bluesky
   post, anyone can read it.` and `Off your profile` / `Kept out of the feed
   and off your profile. Still public data, like an unlisted link.` The note
   `Off your profile also hides what you logged before. Public doesn’t
   share what you logged while it was off your profile.` (web D-38)
   On a form (a workout too) whose named columns hold no choice of their
   own and read Off your profile only because the stored tracker does (05
   `trackerForm.columnsFollowingTracker(fields, visibility: stored public ?
   "public" : "unlisted", inSpace: false, privateOffered: spaces work
   here)`), a status line sits under the choice:
   `trackerForm.columnsFollowWords(names, chosen)`, said only while Public
   is chosen (`Calories will be public too.`, `Calories and Notes will be
   public too.`, `A, B and C will be public too.`, `Four columns will be
   public too.`; `""` while Off your profile; `s1.mjs`). It stays mounted
   while such columns exist (hidden and empty otherwise), so choosing
   Public announces it (natively an `AccessibilityNotification.Announcement`
   when it changes, the text kept in the layout).
2. **Who can like and reply** (`EngagementChoice`): the visible label `Who
   can like and reply` over a `SelectMenu(look: .outline)` of `Everyone`,
   `Followers`, `People you follow`, `Mutuals`, `No one`, the account
   default suffixed ` · your default`; a tracker with no mode of its own
   reads `Everyone`; choosing narrower than it is now adds `Likes and replies
   it already has stay.` Save stamps a real mode (`engagementToSave`).
3. **Posting to Bluesky** (auto-share): connected → `It logs itself from
   another app, so there is nothing to post to Bluesky as you log.`
   Otherwise a checkbox `Post to Bluesky as you log` whose description is
   `Public on Bluesky, though this tracker is off your profile.` (off your
   profile) / `Public, on your Bluesky account.` (on) / `Public, on your own
   Bluesky account.` (off), plus, when on, ` Until you post the first one,
   each opens for you to check.` With the account switch off: `Posting to
   Bluesky is paused for your account. Turn it back on in Settings.` When on:
   - `SelectMenu(label: "When it posts", lead: "Posts")` of the tracker's
     triggers (`triggersFor`): `As you log`; `Streak milestones`; `Hit the
     goal`; `New record`; lists `As you write`; timers `As you record`;
     projects `Every milestone` / `When complete`;
   - `As you log`: `Every` with `ConceptStepper(label: "Post every", 1…365,
     unit: log/logs | entry/entries | session/sessions | milestone/
     milestones)`;
   - checkbox `Include the figure` / `Your total or your streak, with the
     post.`;
   - `ConceptField(label: "Message", note: "optional", maxLength: 200,
     placeholder: "Keeping myself honest.")`;
   - `Preview a post` (secondary sm) → `store.previewTrackerShare(t, share:
     draft share, visibility: draft visibility)` opens the composer with
     what these settings would post; offline adds `You're offline. The
     preview opens, but posting needs a connection.`

### 10.9 From another app (`ConnectionSection.jsx`, `ConnectionFields.jsx`; `useConnectionEditor`, `useConnectionForm`, `utils/connectionForm.js`, `utils/connection.js`)

Number trackers only (`isConnectable`). Writes at once (not with the page's
Save): connecting and disconnecting change how it is logged, so the page's
draft follows (`adoptConnection`, `clearConnection`), and an open edit here
counts as unsaved for the leave guard.

**A Books or Films tracker** (P10, D-31; no artboard, spec §6 "Books and
films"): the section is 14's **`LibrarySectionView(tracker:, online:,
bare:)`** (14 §6.5; its `headingLevel` left at the default 2, as the
web's `TrackerSettings` passes none) in `ConnectionSection`'s place, the
settings view choosing by 14's `Library.libraryOf(tracker)`, `bare` true
on a lone section's page (§10.1). Its connection is fixed at
create, so it has no editor, no Disconnect and no Connect it again: under
the same title, `From another app`, two read rows, `Kept in` · `Bookhive`
and `Counts` · `Books you finish` (Films: `Popfeed`, `Films you watch`),
and, until its past has been counted (`connection.backfilledAt` unset),
the secondary small button `Count the books you’ve already finished`
(`Count the films already in your diary`; busy `Counting`; off while
offline, with the note `You’re offline. This needs a connection.` under
it) → `store.backfillWithFeedback(tracker)`, as Bring in past history
below. 14 owns its words and layout; nothing below applies to it.

**A measured amount** (D-24) connects from whole numbers: its stored scale
is its base unit's, which means nothing for the source's records, so the
editor's unit and precision start at scale 0. Connecting it stops it
measuring: the same `updateTracker` patch clears `dimension` and
`unitOverride` and re-writes every figure it stored in the base unit as the
figure its owner read, at the new precision (`read(v) =
toStored(storedToDisplayNumber(tracker, v, owner: true), newScale)`, 07
`figures`): the goal's `targetValue`, `min`, `max`, `startValue` and each
checkpoint's `value` (04's `GoalPace.mapGoalFigures(goal, read)`, §2.21;
not a count goal), each metric's target on the amount (`basis: "value"`,
not How `count`; a count's target is whole days at scale 0 and stays), the
quick picks (an add pick as a difference, `read(v) - read(0)`, so a °F step
is right) and the entry bounds `min`, `max` (`20 km` a week becomes 20 a
week; its checkpoint at 5 km becomes 5).

**A free amount** (not measured) whose connection is saved at another
precision than the one it stored (the editor's `scale` in the patch)
keeps the figures its owner reads at the new scale: the goal through 05's
`TrackerForm.rescaleGoal(goal, from, to)` (target, start and every
checkpoint; not a count goal, `basis: "count"`), and each metric's target
on the amount (`basis: "value"`, How not `count`, a target set), its quick
picks and its entry bounds as `toStored(fromStored(v, from), to)` (05
`TrackerForm.rescaleAmount`). Vectors (Node 22, from `useConnectionEditor.js`'s
branch over `trackerForm.rescaleGoal`): a sum of 24 from 2 with
checkpoints 8 (`A third`) and 12 (dated 30 Jun), scale 0 to 1: target
240, start 20, checkpoints 80 and 120, the name and the date kept; a value
metric's target 5 becomes 50, a count metric's 20 and a value metric's
How `count` 7 stay; scale 2 to 0: 1250 becomes 13 and a checkpoint 333
becomes 3 (rounded). check-goal-pace.mjs group "the figure movers carry
checkpoints", line 363: `rescaleGoal(g, 1, 2)` of 240 from 10 with 100
(`a`) and 200 gives 2400, 100, 1000 and 2000.

What the save wrote rides to the page as `fields` (07 fact 23): nil when
the connection writes no new shape (not a first connection, the same
source, the same way of counting); else `{ inputMethod: "value", unit,
scale }` (the editor's unit, trimmed, and the precision the save
writes), with two keys added:

- `goal` whenever either branch above wrote the goal: the goal has a type
  and is not a count goal (`basis: "count"`). It rides even with no
  figure moved (a streak's goal is written, and rides, as an unchanged
  copy). A free amount connected at its stored scale writes no goal.
- `metrics` when the metrics were written: a measured amount's when a
  `value` metric, not How `count`, had a finite target; a free amount's
  at another precision when such a metric has any target set (one that
  is not a number becomes 0).

`adoptConnection(connection, fields)` takes them into the draft (§10.11).
Vectors (Node 22, `TZ=Europe/London`; `useConnectionEditor.js` run over
check-tracker-models.mjs' hook stubs, the source `app.bsky.feed.post`,
scratch `0607v/conn.mjs`, re-run as `r12/conn.mjs`): a measured Run with
a streak goal and no metrics → `fields` `inputMethod`, `unit`, `scale`,
`goal` (`{ type: "streak", cadence: { frequency: "daily" } }`, as
stored); a measured Run with no goal and a metric with no target →
`inputMethod`, `unit`, `scale` only; a free amount in `L` at scale 1
with a streak goal and `Most in a day` targeting `"abc"`, connected at
scale 0 → `goal` (the streak as stored) and `metrics` (that target 0); a
free amount in `pages` at scale 0 with a reach of 400, connected at scale
0 → `{ inputMethod: "value", unit: "posts", scale: 0 }`; a free amount whose goal is a count
(`basis: "count"`, 20) with only a `Days logged` metric, scale 1 to 0 →
`{ inputMethod: "value", unit: "posts", scale: 0 }`.
`useWriteAccess` is not called here (03's hook; at `7ad3c23` its one
caller is 14's library sheet).

**Not connected** (one read row `Count records from another app` ·
`Not connected` / `Disconnected` (every day it holds was counted) / `Not
for a rating` / `Only before you log`):

- can connect (`connectOffer`: not a rating, nothing logged by hand):
  `Connect it` / `Connect it again` (secondary sm) → the editor;
- else `New tracker from another app` (secondary sm) → New tracker with
  `kind: .auto`.

**Connected**: the summary rows (`summaryRows`): `Counts` · `Bluesky posts`;
`As` · `How many posts` / `How many new ones` / `A total`; `Reads` ·
`{field}`; `Only when` · `{conditions}`; `Day from` · `{dateField}` (when not
the usual one); `Since` · `{12 Oct}` / `It was connected`; `The days before`
· `Brought in {12 Oct}` / `From {1 Dec}` (only some of them: 05 §2.22's
`pastFromOf`) / `Not brought in`. Then the note `It logs itself,
so there’s nothing to log by hand. It catches up each time you open the
app.` (+ ` Bringing in past history needs a connection, and you're
offline.`) and the actions `Change it`, `Bring in past history` (busy
`Bringing in past history`, disabled offline; `backfillWithFeedback`) and
`Disconnect` → a confirm sheet: title `Disconnect {name}?`, description
`What it has counted stays. From now on you log it by hand.`, foot `Keep it
connected` and `Disconnect` → `disconnectTracker`, toast `Disconnected.
What it counted stays.`

**Editing** (`ConnectionFields`, also New tracker's "From another app"):

0. **From your other apps** (web D-45, 00 C-314; New tracker only;
   `SuggestedSources`, `AppSuggestionsModel`): a radio group of the trackers
   first run suggests (05 §2.28a), three, then `Show {n} more`, each the same
   card as there (11 §9.1: the emoji, the name, `214 in the last 7 days ·
   teal.fm`). A press fills the form under it with the source and its
   conditions, and the name, the unit and the emoji where none was given (what
   the one pressed before filled in makes way); Books and Films turn the draft
   to their own kind. The one the draft counts is lit. Nothing at all while it
   is being read, where nothing is suggested, offline, or when the read failed.
   The store keeps what it read for five minutes, in memory, so first run and a
   Back don't read it again; it is read once more when the connection is back.
1. **Where it counts from**: once it has counted, a read row `Where it
   counts from` · `{source}` with the lock `Fixed once it has counted. To
   count something else, make a new tracker from another app.` Otherwise a
   radio group (legend `Where it counts from`):
   - the note `It reads your own public records and catches up each time
     you open the app, not in the background.`;
   - after a blocked try with nothing chosen: the error `Pick where it
     counts from` (alert icon, ink) and each card marked invalid;
   - over six choices: `SearchField(label: "Search your records",
     placeholder: "Search: posts, plays")`;
   - reading: `Loading` labelled `Reading what's in your account` (two
     skeleton rows); offline with nothing: `You're offline, so what's in your
     account can't be listed. Type a collection name, or come back online.`;
     failed: an error line (alert icon, ink, announced) `Couldn't list
     what's in your account. Type a collection name, or try again.` +
     `Try again`; empty: `Nothing from another app is in
     your account yet. If you use one, type its collection name.`; a
     search with no match: `Nothing matches. Type its collection name
     instead.`;
   - the choices (`sourceChoices`: only the collections the account
     holds, the apps we know first in this order, then the rest by NSID;
     never this app's own or one-per-account records): `Bluesky posts` /
     `Each post you write`, `teal.fm plays` / `Each song you play`
     (`fm.teal.feed.play`, the collection teal.fm's scrobblers write
     now), `teal.fm plays` / `Each song you play, in the older collection`
     (`fm.teal.alpha.feed.play`; an account can hold either or both, and
     the line is what tells the two cards apart; both are dated by
     `playedTime`, the only date a play carries; 2026-12-31),
     `Bluesky likes` / `Each post you like`, `Bluesky reposts` / `Each post
     you repost`, `Bluesky follows` / `Each account you follow`, `Bookhive
     books` / `Each book on your Bookhive shelf` (`buzz.bookhive.book`,
     its day `finishedAt`), `Popfeed diary` / `Each film, show or book in
     your Popfeed diary` (`social.popfeed.feed.log`, its day
     `experiencedOn`), else the NSID with `From {domain}`; icons bubble,
     play (both of teal.fm's), heart, share, people, else plug (Bookhive and Popfeed take the
     plug: 05's `KNOWN_SOURCES` lists them, and the icon map has no
     entry for either); six shown, then `Show all {n}`; once one is chosen by tap
     the list folds to it with `Choose another`. A connection built here
     that counts a library's records with its condition among its own (14
     §2.1's `libraryOfConnection`: How many of Bookhive's
     `buzz.bookhive.book` with a condition `status` is
     `buzz.bookhive.defs#finished`, or of Popfeed's
     `social.popfeed.feed.log` with `creativeWorkType` is `movie`; other
     conditions and the date it counts on don't matter, scratch
     `12v/v/hb.mjs`) is a Books or Films tracker from then on, everywhere:
     there is no flag. In New tracker the draft turns
     as that condition is added (05's `kindOf` reads `books`), so this
     form gives way to `LibraryDraftFields` and the who step loses `A
     private space` (scratch `12b/handbuilt.mjs`). The port follows the
     web; §12.4 and 14 §11 hold the question;
   - `Type a collection name` / `For an app that isn't listed` (edit icon)
     which opens `ConceptField(label: "Collection name", placeholder:
     "app.bsky.feed.post", hint: "Its records are named like
     app.bsky.feed.post.", no autocapitalise/autocorrect)` with errors `Write
     it like app.bsky.feed.post`, `That's this app's own records, so it would
     count itself`, `There's one of those per account, so there's nothing to
     count`, `Type the collection name`.
2. **What it counts** (radio, legend `What it counts`; `metricOptions`):
   `How many {posts}` / `Each {post} counts once, on its day.`; `How many
   new ones` / `A value counts the first time it shows up{, like a new
   artist}.`; `A total` / `Adds up a number in each {play}{, like the
   seconds played}.` New ones and a total open `ConceptField(label: "The
   field it reads", placeholder: "duration" | "artists.artistName" (either of
   teal.fm's collections; a play's artists are a list, read through,
   05 §2.21.2) | "langs", hint:
   "A dot path for a field inside, like embed.external.uri.")` (error
   `Choose the field it reads`) and **Suggest fields** (secondary sm,
   search icon, busy `Reading a few {posts}`, disabled offline with `Needs a
   connection`; failed: an error line with the alert icon, announced,
   `Couldn't read your {posts}. Try again.`); once read,
   `Fields in your {posts}` as a two-column `PickGroup` of paths, or `No
   number fields in these {posts}.` / `No fields to count in these
   {posts}.`. A read sample also feeds field suggestions to every path field
   (natively a suggestions `Menu` or `.searchSuggestions`).
3. Settings, when the save also sets how it counts: `Unit` (placeholder the
   source's plural) and, for a total, `How precise` (no note; fixed with
   the lock note `fixed by the days before {12 Oct}` / `fixed by the days it
   counted` when kept days fix it).
4. **Conditions and dates** (`ConceptDisclosure`, meta `None`, `1
   condition`, `2 conditions · playedTime`; opens by itself when there are
   conditions or a custom date, or a condition error after a try):
   - `Count a {post} only when` (heading); each condition a sunken card
     `Condition {n}` with `Remove` (`Remove condition {n}`), `Field`
     (placeholder `embed.$type`), `Test` (`is`, `is not`, `contains`,
     `exists`, `is empty`) and, when the test needs one, `Value`
     (placeholder `app.bsky.embed.external`); errors `Name the field this
     checks`, `Give it a value to match`. `Every condition has to match.`
     with two or more; `No conditions: every {post} counts.` with none. `+
     Add a condition` (focuses the new condition's Field).
   - `ConceptField(label: "The date it counts on", placeholder: usual,
     hint: "The field that puts each {post} on a day. Left blank, it's
     {createdAt}.")` with suggestions `Dates in your {posts}` / `No dates in
     these {posts}.`
5. **Preview** (heading `Preview`; a whole read of the collection, 450 ms
   after the draft settles, once it could be saved; NET):
   - offline: `The preview needs a connection. It counts once you're back
     online.`; failed: an error line with the alert icon, announced,
     `Couldn't read your {posts}.` + `Try again`;
     reading: `Loading` `Reading your {posts}` with two skeleton lines and
     seven skeleton bars;
   - read (`previewWords`, announced politely): the headline `{12 posts}
     on {5 days}` / `{n} different values over {d days}` / `{x} {unit} in
     all, over {d days}`, or `No {posts} in your account yet` + `It starts
     counting with the next one.`, or `None of your {n posts} count` + `Check
     the conditions, or the field it reads.` / `Check the field it reads.` /
     `Check the date field.`; the today line `Today: {2 posts}.` / `Today:
     none yet.`; `Last 7 days` (hidden label) `MiniBars` (letters, today
     last, height 48) labelled `Last 7 days: {Mon 12}: {2 posts}, …`; the
     past line (`{3} of those days are before today, so they come in only if
     you bring in past history.`, `All of those days are before it was
     connected on {12 Oct}. They were brought in on {14 Oct}.` …); the cap
     line `It read your latest {n posts}. Older ones aren't counted.`
6. **Bring in past history** (checkbox; `… again` when brought in before
   and counting the same way is hidden): descriptions in New tracker `Adds
   {the 12 days} before today too. Without it, it counts from today on.`
   (connecting again: `Counts {the 12 days} before today too. Without it,
   the days it counted keep their count.`); in settings `Adds {the 12 days}
   before it was connected{ on 12 Oct}.` / `Counts {the 12 days} before {12
   Oct} again, the new way.`; offline: disabled, `Bringing in past history
   needs a connection. You can do it later from its settings.`
7. Notes under the form: connecting a tracker check-ins ask for:
   `The {Evening} check-in stops asking for it.` (`The {Evening and Morning}
   check-ins stop asking for it.`); with a goal `Its goal stays and measures
   what it counts from now on.`; changing a connected one's definition:
   `Saving counts the days since {12 Oct} again, the new way.` (+ ` The days
   brought in before that keep the old count unless you bring them in
   again.`).
8. After a blocked try: the reason line `{blocker}.` (`Pick where it
   counts from`, `Name the records like app.bsky.feed.post`, `Pick records
   from another app`, `Choose the field it reads`, `Finish or remove the
   condition`) and focus moves to the source group when nothing is chosen.
9. Foot: `Cancel` and `Connect it` / `Save the connection` (primary, or
   secondary while the page's own Save shows; busy `Connecting` /
   `Saving`); offline and not yet connected: `You're offline. It starts
   counting once you're back online.` Toasts after save: `Connected.
   Bringing in past history…`, `Connected. It logs itself from now on.`,
   `Connected. It starts counting once you're back online.`, `Saved.
   Bringing in past history…`, `Saved.`, `Saved. Counting the past
   again…`, `Saved. It counts the new way from {12 Oct}.`, `Saved. It counts
   the new way from now on.`; a blocked save toasts `{reason}.`

Leaving with an unsaved connection edit asks (`Leave without saving the
connection?`, `Your change to what {name} counts isn't saved yet.`, `Keep
editing` / `Leave`), even for a move to another section (the connection
form keeps its draft only while on screen).

### 10.10 More (`MoreSection.jsx`)

- `Duplicate` (secondary sm, busy `Copying`) → for a health tracker outside
  a space, the sheet of §7.12's Track this too first (D-35), its button
  `Duplicate`, and the answer is what the copy gets; any other copy is never
  more visible than its original. Then
  `store.copyTracker(substrate, {…value, name: copyName(name)}, source: nil,
  space: spaceOf(t))` (`{name} copy`, the name held to 95 graphemes); toast
  `Made {Run copy}.` (`Made a copy.` when the copy has no name); then
  replace this page with the copy's page, carrying the made toast (§1.2) so
  a copy the server refuses says so there and the toast goes.
- `Archive` / `Unarchive` → `store.toggleArchive(t)`; toast `{name} is
  archived. Its history stays.` / `{name} is back in your trackers.`;
  archived adds `Archived: kept with its history, out of your lists and
  check-ins, and nothing can be logged until it is back.`
- `Export CSV`, `Export JSON` (disabled when nothing to export) with `A file
  of its {n} entr{y|ies}, saved to this device.` / `Nothing logged yet, so
  nothing to export.` (project: `A file of its {n} step(s), saved to this
  device.` / `No steps yet, so nothing to export.`). Natively: build the
  file with TrackerKit `ExportData` and offer it through `ShareLink`
  (Save to Files, AirDrop). The CSV is built with the
  store's `partsState` (05 `exportData.exportTrackerCsv(…, partsState:)`),
  so a form's private columns are joined in. Both files are built from
  the stored rows (02's `entriesByTracker`), never from the heart rate
  20's Apple Health view adds to a row on this device (C-231; 25 §7's
  Export row adds a line for a tracker whose figures stay on this device).
- **While private values aren't all here** (P8.3, P8.6; not a project, not
  with nothing logged): `hold` is 08's `privatePartsHold(t, entries,
  partsState)` (a form's private columns) and, only when an entry is
  `auto` (only an import carries a route), `routeWait` is
  `fieldPrivacy.routeHold(t, entries, partsState)` (a workout's private
  routes); each is nil, `.loading` or `.unavailable`. The names are the
  private columns' labels (trimmed, else the key) then, with a route
  wait, `its routes`. The CSV carries no route, so only a column hold
  makes `Export CSV` wait (disabled while `.loading` with private
  columns); `Export JSON` waits (disabled) while either is `.loading`. The
  note in place of the usual one (`privateExportNote`, module-private;
  lead `Export` when the CSV waits, else `Export JSON`; `it’s` for one
  name that isn't `its routes`, else `they’re`):
  - loading: `{lead} waits for {names}: {it’s|they’re} kept in your
    private space, which hasn’t loaded yet.`
  - unavailable (exported without them): `A file of its {n} entr{y|ies},
    saved to this device, without {names}: {it’s|they’re} kept in your
    private space, which isn’t available here.`
  Vectors (node, `s4.mjs`, a copy of the function): `Export waits for
  Heart rate: it’s kept in your private space, which hasn’t loaded yet.`;
  `Export waits for Heart rate and Calories: they’re kept …`; `A file of
  its 15 entries, saved to this device, without Heart rate: it’s kept in
  your private space, which isn’t available here.`; `Export JSON waits for
  its routes: they’re kept in your private space, which hasn’t loaded
  yet.`; `A file of its 5 entries, saved to this device, without its
  routes: they’re kept in your private space, which isn’t available
  here.`; `Export waits for Heart rate and its routes: they’re kept …`.
- `Delete {name}` (secondary sm) → sheet `Delete {name}?`, description
  `This deletes {name} and its {n} entr{y|ies} from your account. It can't be
  undone.` / `This deletes {name} from your account. It can't be undone.`,
  foot `Keep it` and `Delete` (destructive). On Delete: leave first (pop to
  Trackers; nothing is left to save), then `store.deleteTracker(t)`; toast
  `Deleted {name}.` or (error) `Couldn't delete {name}. Try again.`

### 10.11 Save, removal and leaving (`TrackerSettings.jsx`)

- Save (`TrackerSettingsModel.save`, port of `useTrackerSettings`): a
  blocker toasts `{blocker}.` and writes nothing. A save that would remove
  stored columns or totals first asks: sheet `Remove {Sets and the Volume
  total}?`, description `What was logged in them stays in your entries, but
  it won't show anywhere.{stops}`, foot `Keep them` / `Remove and save`.
  `removed` is 05 `trackerForm.removedParts(tracker, draft)` → `{ columns,
  totals, metrics }` (a workout's column turned off counts as removed;
  `metrics` are the names of the stored metrics the save would break, which
  are saved as they are, never dropped); `{stops}` is ` {names} stops
  counting.` for one, ` {A and B} stop counting.` for more, `""` for none
  (`stopsWords`, module-private). Vectors (node, `s3.mjs`, `--variant
  metrics`): Strength dropping Weight → title `Remove Weight and the
  Volume total?`, description `… won't show anywhere. This week’s volume
  and Heaviest stop counting.`; dropping only the Volume total → `Remove
  the Volume total?`, ` This week’s volume stops counting.`; Ride dropping
  Moving time → `Remove Moving time?`, ` Speed and Pace stop counting.`
  Then, in
  one go: first, a save that keeps a form column's values in your private
  space for the first time (a column made private that the stored tracker
  didn't hold as private) or moves a workout's routes there (`routes`
  becomes private, not stored private), on a tracker outside a space,
  needs your private space: `readyPrivateSpace(needed, online:)` passes
  when it isn't needed or the space exists; offline it toasts (error)
  `You're offline. A private space is made the first time you use one, so
  try again when you're back.` (`PRIVATE_SPACE_OFFLINE`) and writes
  nothing; where spaces don't work it toasts (error) `Private spaces aren’t
  available here, so no column can be made private.`
  (`PRIVATE_SPACE_UNAVAILABLE`) and writes nothing; else it makes it
  (`SpaceStore.ensurePersonalSpace()`, NET, its own failure toast; a
  failure writes nothing). Then one `updateTracker` with `settingsPatch`
  (only what changed, and every stored figure at the precision and measure
  the record is left with, 00 C-255;
  locked keys held; a counter's guardrails kept; never a blank name; at
  `ddecb23` it carries the metrics, a column's visibility, a measure, the
  sport and the routes as they changed) plus
  the goal, visibility, engagement (`engagementToSave`), share (off when
  disabled) and merged milestones; then each check-in membership flip, each
  area flip (`toggleFolderMember(folder, uri)`, 02's: it goes through the
  area's split, so a tracker in your private space is listed in the area's
  private part, never the public folder) and a new area (`createFolder(name:,
  members: [uri])`, likewise split); reload the draft from the store; toast
  `Saved`. Then, natively, on a workout tracker this device reads from
  Apple Health, a Save that turns a column or routes on, makes a column
  more visible or adds a read type opens 25's link sheet on the saved page
  (origin `.scope`, 25 §3.3; C-233: this Save is its hook); nothing
  opens when neither of its steps applies, and the Save is never undone.
- The areas a tracker is in are read with their parts (08
  `areas.areasWith(uri, folders, folderParts)`), so one in your private
  space shows the areas whose part lists it; the choices are
  `folderChoices(allFolders, tracker:, partSpace: store.privatePartSpace())`
  (§10.4), with `spaceKind` from the tracker's space (05
  `trackerForm.areaSpaceKind`) and `partWritable` 08
  `areas.canJoinArea(tracker, partSpace:)`.
- `adoptConnection(connection, fields)` (§10.9) drops `dimension` and
  `unitPick` from the draft (only for a connection written; clearing one,
  `adoptConnection(nil)`, leaves them); with `fields` it takes their input
  method, unit (an empty one clears the draft's) and precision, and, when
  `fields` carries them (§10.9: the goal whenever it has a type and isn't
  a count goal, a streak's as an unchanged copy), `fields.goal` (the goal
  form starts over: `goalKey` bumps and the goal baseline moves, even for
  that copy) and `fields.metrics`, into the draft and its baseline both,
  so the page doesn't read the old measured figures as unsaved edits.
- **The stored tracker changing under the page** (a write the server
  refused and the store reverted, another device's edit arriving with a
  resync): while nothing is unsaved and no save runs, the draft follows it.
  A re-read whose value and space are the same as the one the form was
  loaded from only moves the baseline (every resync hands a new object);
  a real change reads the form again, the same tracker's column rows
  keeping their ids (05's `TrackerForm.keepRowIds(prev, next)`: a
  dataset's `fields`, a game's `roundFields` and the `rollups`, matched by
  stored key), so focus stays in the row it was in. When the re-read goal
  differs from the draft's (`goalEquals`), the goal form starts over (the
  web bumps `goalKey`, remounting `GoalFields`, which holds its own
  figures). An unsaved edit is never overwritten.
- Blockers (`settingsBlocker`): `Name it to save`; `Name every column that
  holds data`; `Name your column to save`, `Add a column to save`, `Name
  your score column to save`, `Add a score column to save`; `Make the top of
  the range higher than the bottom`; `Fix how {Volume|the total} is worked
  out, or remove it`; `Choose what the goal measures`; a workout's `Pick a
  sport to save` and `Pick a column to save` (after the two name rules,
  before the rest: `settingsBlocker` is `createBlocker` with ` to continue`
  made ` to save`); a connection's reason `… to save`; last, a goal's
  marked checkpoints (P9.2, D-30; §10.6 "The plan"): `Fix the marked
  checkpoint to save`, `Fix the {2} marked checkpoints to save` (05's
  `TrackerForm.checkpointBlocker(goal)` over 04's
  `GoalPace.checkpointProblemCount`: a checkpoint at or past the target, dated
  after By when or before the plan's start, or not past one dated before
  it), the marks already on the cards. Vectors (check-goal-pace.mjs group
  "Save and Next stop on a marked checkpoint", line 371: a books goal of 24
  with a checkpoint at 30 gives `Fix the marked checkpoint to save`;
  check-tracker-form.mjs group "Save’s blocker counts the marked
  checkpoints (checkpointBlocker)", line 2125; `12a/plan-vectors.mjs`: two
  marked, `Fix the 2 marked checkpoints to save`; with no name as well,
  `Name it to save` comes first).
- **Leaving with unsaved changes** (back, a deep link, the app's movers;
  not a move between `…/edit` and `…/edit/<section>`): a sheet `Save your
  changes?`, description `Your changes to {name} aren't saved yet.`
  (`… Saving removes {parts}.{stops}`, the same `{stops}` as the removal
  sheet; or, when Save is blocked, `Your changes to
  {name} can't be saved as they are: {blocker, lower-cased first letter}.`),
  close label `Keep editing`, foot `Discard` (leave without saving) and
  `Save` (disabled when blocked; leaves once saved). Natively:
  `.navigationBarBackButtonHidden(dirty)` with a custom back item that runs
  the question (the swipe-back gesture is off while hidden), and
  `AppRouter` asks the screen's `canLeave()` before a programmatic move. A
  tab switch keeps the page (and its draft) alive, so it needs no question.
  Delete sets the bypass first; Duplicate doesn't, so with unsaved edits
  opening the copy asks, as on the web.
- **An account change over unsaved changes** (P9.1, §1.6). 11 §2.1
  empties every tab's path on a switch, an added account or a sign-out
  that carries on, this page's too, so a draft kept alive in another tab
  (the tab bar shows on this page) would go unasked. The web never has
  this page open behind its Accounts row (You and Settings only), and its
  `beforeunload` guard (`TrackerSettings.jsx`, while dirty) asks before
  any reload over unsaved changes, which is what a switch is there.
  I-79: (a) the change drops the draft unasked; (b) before 03's
  switch or sign-out runs, 11 asks every tab's top screen `canLeave()`
  and, for this page, selects its tab and runs the question above: `Keep
  editing` stops the change, `Discard` or a Save lets it go on. Default
  (b), the web's `beforeunload` rule and this page's own `canLeave()`
  rule. 11's check-in setup asks already on a tab switch (11 §7.1), so
  it is never left unsaved behind the Accounts row: this page is the one
  case. 11 has taken (b) (11 §2.1, C-197) and 03's switch and
  sign-out wait for it (03 §3.4).

---

## 11. New tracker (D7 to D10, DD4, DD4-phone, one page; `screens/create/*`; `useCreateTracker`, `useTrackerDraft`, `utils/trackerForm.js`, `utils/trackerDraft.js`)

### 11.1 Entry

`FlowRoute.newTracker(step: .kind, kind: nil | .auto | .books | .films,
startIn: nil | .personal)` presented as a `fullScreenCover` (file 11 §2.5
`FocusScreen`): from Trackers' `+ New`, the iPad sidebar's `New tracker`
(`N`), the empty Trackers state, `New tracker from another app` in a
tracker's settings (`kind: .auto`, From another app already chosen),
Settings → Private spaces "Just you" (`startIn: .personal`: who can see it
starts on your own private space), the deep links
`/trackers/new[/details|/goal|/who|/all][?kind=auto|books|films]
[?in=personal]` (`?kind=books` and `?kind=films` start on Books or Films
already chosen, `pickKind(nil, kind)`, P10; any other `kind` is ignored),
and App Intents. A link to a later step with nothing chosen starts at the
first step still to do (`reachableStep`).

### 11.2 The frame

- **FocusBar**: phone: a close button (label `Cancel the new tracker`), a
  four-segment progress (label `New tracker progress`, value `Step {n} of
  4`), `{n} of 4`; iPad (DD4): `✕ Cancel` with an `Esc` hint · `New
  tracker` · `{n} of 4`, the button's label still `Cancel the new tracker`
  (it starts with the visible word) and the hint hidden from VoiceOver,
  given instead as the button's `.keyboardShortcut(.escape)`. The one page
  shows no step count.
- **Phone**: the step's title (display 32/36 at 800; the screen's `h1`),
  the goal step's lede `Optional. You can change it any time.` (15/20 at
  500 `dim`), the step body (14 pt gaps), then a text button `Set everything
  on one page` (on the one page: `Go step by step`); the **flow foot**
  pinned at the bottom through 10's `.scrollFoot(hint: step) { … }` (10
  §6.5; the web's `<ScrollFoot hint={step}>`; padding 12/16/30, hairline on
  top): while the step runs on under it, a 32 pt fade of `page` hangs from
  its top edge (lifted while a hardware keyboard is connected); the web's
  arrow over the foot is not drawn on iOS, and in its place the scroll
  indicator flashes when the flow opens and at each new step (10 §6.5,
  decided there). In the bar: after a blocked
  press the reason (13/18 at 600 `dim`, centred, announced), then `Back`
  (secondary; not on the first step or the one page) and the primary (full,
  56 pt, busy `Creating`): `Next` (kind), `Next: goal` (details), `Next:
  when and who` (goal), `Create {name}` or `Create it` (who, one page);
  **`Pick an emoji`** on any step while the one thing stopping it is the
  emoji (web D-37: `blocker === EMOJI_BLOCKER`;
  `CreateTrackerState.primary(_:cal:)`), and pressing it then opens Pick an
  emoji (§10.4.1) from the Details' emoji button (the name is asked first,
  as before, and focused); the
  primary's words stay on one line and truncate (its accessibility label
  keeps every word).
- **iPad (DD4)**: three columns in a 1280 pt measure: the **step list**
  (180 to 220 pt, sticky): each step `What kind`, `Details`, `Goal`, `When
  and who` with a state (done: a check; current: the ink-ringed card; to
  do: its number) and a value under it (done: `An amount`, `Run`, `20 km a
  week, in total` / `No goal`, `Off your profile` / `Public` / `A private
  space`; to do: `Optional`, `Check-in and sharing`), done steps are buttons
  that go back to them; then the one-page link (on the one page the step
  list is not drawn, only `Go step by step`). The **form** (360 to 520
  pt): title 36/42, the body, the foot under the form (`Back` outline, the
  primary with an `Enter` hint, no hairline; the web's foot sticks to the
  window's foot only when the form is taller, and it is the same
  ScrollFoot, so the port places it with `.scrollFoot(background:
  Palette.canvas, hint: step)` and it fades only when the form runs on
  under it). The **preview** rail `How it will look`
  (300 to 360 pt, §11.6). Return in a field submits the step (Next/Create);
  Esc cancels.
- Steps replace one another (no stack inside the cover); the system has no
  back gesture inside a cover, so `Back` is the button. A step change moves
  as a step (spec §3.5, the web's `step-forward` / `step-back`): the step's
  content slides 32 pt the way it goes and fades through (`--dur-step`,
  300 ms, the old step mostly gone before the new one shows), while the
  FocusBar and the foot hold their place and crossfade only where they
  change; under Reduce Motion it changes at once.
  Natively an `.id(step)` on the step body with an asymmetric
  `.transition` (`.move` plus `.opacity`) driven by the direction; not the
  View Transitions API. Each step is a page (spec §8): the control that
  moved on lets go, and VoiceOver focus lands on the new step's title (an
  `@AccessibilityFocusState` on the h1 after the change).
- **Leaving** once a kind is chosen (Cancel, Esc, swipe-down): a sheet
  `Leave without making {name}?` / `Leave without making it?`,
  description `What you've set up so far isn't kept.`, close label `Keep
  setting it up`, foot `Keep going` / `Leave`
  (`.interactiveDismissDisabled(hasDraft)` and the question on Cancel).
- A blocked press shows the reason and moves focus: with no kind chosen
  yet (step 1, or the one page), to the first kind card, and the reason
  describes the kind group (`.accessibilityHint` on it while held, the
  web's `aria-describedby`); with A workout chosen and no sport yet (step 1,
  or the one page), to the first sport card, the reason describing the
  sport group the same way; on details or the one page to the source group
  (from another app, nothing chosen), to the invalid connection field, else
  to `Name`. The reason line is always mounted (empty until a blocked
  press) so its words are announced when they arrive.

### 11.3 Step 1, What kind (D7; `KindStep`, `KindGrid`)

- Title `What do you want to track?`
- `SearchField(label: "Search tracker ideas", placeholder: "Or search ideas:
  water, sleep, guitar")` (`/` focuses it with a hardware keyboard); Return
  starts the first idea. From two characters: an announced count `{n}
  idea(s)` / `No ideas match`, and a section headed `Ideas` (or `No ideas
  match. Pick a kind below.`) listing up to six presets (`searchIdeas` over
  `SEARCH_PRESETS`, the onboarding presets less the workout templates and
  Bike maintenance, which A workout and New area reach, since `ddecb23`;
  vectors `s2.mjs`: `run` → `Run 100 km this month (An amount · km)`,
  `Build log (Notes)`, `Garden log (Notes)` (over all presets `Running`
  would lead); `ride`, `swim`, `bike` → no ideas; name starts with, a word starts with, contains,
  then unit/blurb/description/categories/vocabulary; accents folded,
  case-insensitive; ties by shorter name, then alphabetical; each name
  once), each a row: a 40 pt `RowIcon` in the idea's
  colour with its glyph, the name, `ideaWords` (`An amount · km`); tapping
  one takes its whole draft (`draftFromIdea`: name, colour, settings, goal)
  and goes to Details.
- The kinds (radio `ChoiceGroup`, legend `Kind of tracker` hidden, a grid of
  `ChoiceCard(layout: .tile)`, two columns on a phone, three on iPad):
  `Yes or no` / `Meditated, vitamins`; `A count` / `Glasses of water,
  pages`; `An amount` / `Km run, kg, money`; `A rating` / `Mood, energy,
  pain`; `Time spent` / `Sleep, practice, a clock`; `Notes` / `A garden log,
  a journal`; `A form` / `Lifts, meals`; `A workout` / `Runs, rides, swims`
  (the run glyph; D-28); `A project` / `Steps to a finish
  line`; `A game` / `Darts, tennis, golf`; `Books` / `Kept in Bookhive`
  (the book glyph) and `Films` / `Kept in Popfeed` (the film glyph; both
  P10, D-31, no artboard, spec §6 "Books and films") (twelve, 05
  `trackerForm.KINDS`);
  then across the width, outlined, `From another app` / `Logs itself from
  Bluesky posts or teal.fm plays` (plug). Each with its kind icon (file 10
  §7). The chosen card: 2 pt ink ring and a filled check badge. Picking
  the same kind keeps the draft; another kind re-seeds its settings and
  drops a goal or connection (`pickKind`), keeping name, colour and
  question; any kind change also drops metrics and a measure.
- **Books or Films** (`pickKind` → 05's `pickLibrary`): an amount counted
  in whole numbers (scale 0, unit `books` / `films`, no measure) with the
  library's connection (14 §2.1; its `connectedAt` stamped at create), no
  goal, and the past counted (`connectionBackfill` on); the name becomes
  `Books` / `Films` when none was typed or it was the other library's
  name, else a typed name stays. Leaving it for From another app starts
  that empty (`connectionBackfill` off); for any other kind the
  connection goes. Vectors (Node 22, `TZ=Europe/London`; check-tracker-form
  .mjs group "kinds: plain words, each maps to one substrate and input",
  line 49, and "Books and Films (D-31): the library connection, fixed,
  named, the past brought in", line 89; 1459/1459 pass; scratch
  `12b/preview.mjs`): `KINDS.length == 12`; `books` and `films` →
  `number`/`value` and `kindOf` reads them back; Books named `Books`, unit
  `books`, scale 0, the past on, no goal, counting `buzz.bookhive.book` on
  `finishedAt` where `status` is `buzz.bookhive.defs#finished`; Books →
  Films renames it `Films` (unit `films`, `social.popfeed.feed.log`); a
  typed `Reading 2027` stays; From another app after Books has no
  collection and the past off; An amount after Books has no connection;
  the step list's value `Books` / `Films`.
- **Sport** (`SportGrid`, only once `A workout` is chosen, under the kinds;
  no artboard, built from `ChoiceGroup` and `ChoiceCard` as the kinds are):
  a radio group, legend `Sport` (visible), a grid of tile cards in words
  only, one row high (the row height, the word centred; the check badge
  top right): `Run`, `Ride`, `Swim`, `Walk`, `Hike`, `Row`. As it appears
  with none chosen it scrolls into view clear of the foot
  (`ScrollViewReader.scrollTo`), never moving focus. Choosing one is 05
  `trackerForm.pickSport(draft, sport, system:)`: the `workout-{sport}`
  template's name (unless one was typed), colour (unless set), columns and
  default metrics; choosing another later re-seeds them, keeping a typed
  name. So there are still four steps. Vectors (`s2.mjs`, metric): Run →
  `Running`, brick, metrics `This week’s distance`, `Pace this month`,
  `Longest run`, `Runs this week`; Ride → `Cycling`, mustard, `This week’s
  distance`, `Speed this month`, `Longest ride`, `Rides this week`; Swim
  → `Swimming`, slate; Walk → `Walking`, moss; Hike → `Hiking`, kraft; Row
  → `Rowing`, plum (each with `Pace this month`, `Longest {swim}`, `{Swims}
  this week`). The step list's value reads `A workout · Run` (`A workout`
  until a sport is chosen).
- Blockers: `Pick a kind to continue`; a workout with no sport `Pick a
  sport to continue`.

### 11.4 Step 2, The details (D8, DD4; `DetailsStep`)

- Title `The details`.
- Phone only, unless no check-in can ask (a space, from another app,
  Books or Films): the live **check-in card preview** (group labelled
  `Preview of the check-in card`) with D8's `Preview` badge (§11.6).
- Then: `Name`, `What the check-in asks`, `Unit` + `How precise` (or `Each
  tap adds`), `Colour`, `Quick picks` (amount, count), the kind's own
  settings (§10.5 step 4; the yes/no `To do` / `To stop`, rating range and
  words, categories, note style and words, columns and totals, steps and
  finish date, the game editor). On a phone the swatches wrap to two rows
  at narrow widths (DD4-phone); D8 puts `Unit` and `How precise` side by
  side at 390 pt, DD4-phone stacks them: use `ViewThatFits`. An amount has
  `Measures` first (§10.5 step 2; a measured one's picks in its unit), and
  a form's number columns their own Measures (§10.5.3).
- A form's columns say who can see them here (§10.5.3's `Who can see it`),
  drawn against the account default (the `privacy` the create state
  carries: `{ visibility: the choice so far, inSpace, privateOffered:
  spaces work here }`) before step 4 picks the tracker's own; a column
  that reads Off your profile here only because of that default follows
  the tracker (step 4 says so).
- A workout: `Name` (its sport's name already in it), `What the check-in
  asks` (`Did you run today?`), `Colour`, then `WorkoutEditor`'s columns
  checklist and each column's `Who can see it` card (§10.5.6; no Unit, no
  Routes in New tracker). With every column off: `Pick a column to
  continue`.
- From another app: the connection form first (§10.9, `ConnectionDraftFields`:
  choosing a source names the tracker and fills the unit until you type
  your own; `Bring in past history` is the draft's `connectionBackfill`),
  then `Name`, `Unit` (+ precision for a total), `Colour`.
- **Books or Films** (P10, D-31; no artboard, spec §6 "Books and films"):
  `Name` (`Books` or `Films` already in it; placeholder the same, §10.4),
  `Colour` (surface `page` on a phone, `canvas` on iPad), then 14's
  **`LibraryDraftFields(library:, backfill:)`** (14 §9.7; `library` 14's
  `Library.libraryOf(substrate:connection:)` of the draft, `backfill`
  bound to the draft's `connectionBackfill`): a checkbox `Count the books you’ve
  already finished` with the description `From your Bookhive shelf, each
  on the day you finished it.` (Films: `Count the films already in your
  diary`, `From your Popfeed diary, each on the day you watched it.`),
  on at the start (05's `pickLibrary` sets `connectionBackfill`), then
  `PrivacyNote(kind: .public)` `Books you add are saved to your Bookhive
  shelf, where anyone can see them.` (`Films you log are saved to your
  Popfeed diary, where anyone can see them.`). No check-in card preview,
  no question, no unit or precision, no quick picks: it logs itself, its
  unit is fixed and its connection is the library's. 14 owns the fields'
  words and drawing; 12 places them here and on the one page (§11.5).
- Blockers (`createBlocker`): a workout's `Pick a sport to continue` and
  `Pick a column to continue` first; from another app the connection's reason + `
  to continue`; `Name it to continue`; `Name your column to continue` /
  `Add a column to continue`; `Name your score column to continue` / `Add a
  score column to continue`; `Make the top of the range higher than the
  bottom`; `Fix how {Volume} is worked out, or remove it`; `Choose what the
  goal measures`.
- Moving on to Goal gives a yes or no its habit goal once (`seedGoal`:
  a daily streak, or a daily limit of 0 to stop); choosing `No goal`
  afterwards sticks.

### 11.5 Step 3, Want a goal? (D9) and step 4, When, and who sees it (D10)

- Goal: title `Want a goal?`, lede `Optional. You can change it any
  time.`, `GoalFields` (§10.6), with its plan (§10.6, "The plan") for a
  goal that builds over time, but no entries and no add request (the web's
  `GoalStep` passes neither), so Add starts halfway from nothing (`12` for
  24 books) and the example names measure from nothing too. Only a
  marked checkpoint blocks it (P9.2, D-30; 05's `TrackerForm.stepBlocker(
  "goal", draft)`, which is `checkpointBlocker(goal)`): `Fix the marked
  checkpoint to continue`, `Fix the {2} marked checkpoints to continue`,
  shown in the flow foot after the press (§11.2), focus staying where it
  is (the marks are on the cards). `reachableStep` stops a link to the who
  step at the goal step while it is blocked; the who step and the one page
  show `createBlocker`'s words, the checkpoint one last (after a missing
  name, which takes the focus to `Name` on the one page). The step list's
  value is the goal's line with its span (05's `goalLineFor`: `24 books in
  all by Dec 31`). Vectors (`12a/plan-vectors.mjs` over 05's
  `trackerForm.js`; check-goal-pace.mjs line 371, check-tracker-form.mjs
  line 2125): a checkpoint at 30 on 24 books blocks the goal step with
  `Fix the marked checkpoint to continue`, two with `Fix the 2 marked
  checkpoints to continue`; details is not blocked by them (`""`);
  `reachableStep("who", draft)` is `goal` while one is marked, `who`
  otherwise.
- Who: title `When, and who sees it`:
  1. `CheckinChoice` (§10.7, legend `Ask me in`; blocked in a space, from
     another app, or for Books or Films with the same sentences: a library
     logs itself, 05's `logsItself`, so `It logs itself from another app,
     so a check-in has nothing to ask.`).
  2. `VisibilityChoice` (legend `Who can see it`): `Public`, `Off your
     profile` (the account default carries a `Default` badge: D-6, absent
     means Public, D-35; **a health tracker has nothing chosen and no
     badge**, read as its name is typed, and Create waits: `Pick who can see
     it to continue`, the focus going there), and, where Spaces work, `A
     private space` /
     `Only you, or a group you pick. It can't be moved out later. {not
     encrypted}` (with only your own space: `Only you. It can't be moved out
     later. {not encrypted}`); with groups, choosing it opens
     `SelectMenu(label: "In which space", lead: "In")` (the name starts with
     its visible lead) with `Just you` and each group by name (`A group`).
     Books and Films never offer `A private space` (P10, D-31: their
     records are their app's, public): the create state's `spaces` is nil
     for them, as where spaces don't work, and a space chosen before (by
     `?in=personal`, or before the kind became Books or Films) reads as
     the account default, so the step never dead-ends on a choice it
     doesn't show. `createBlocker`'s `Books and films can’t go in a private
     space` is a backstop New tracker never reaches (check-tracker-form
     .mjs line 89; Create passes no `space` to it).
     `{not encrypted}` is `SpaceCopy.notEncrypted`, D-8's decided words: `A
     space limits who can ask for the data. It isn’t encrypted: the server
     that hosts your account, and any app you sign in to, can still read
     it.`
     Under it, for a form or a workout whose columns follow the tracker
     (`followingColumns`: 05 `trackerForm.columnsFollowingTracker(fields,
     visibility: the account default, inSpace: false, privateOffered:)`,
     the columns step 2 drew Off your profile only because of the
     default), the status line `ColumnsFollowNote`:
     `trackerForm.columnsFollowWords(names, visibility)` while Public is
     chosen (`Calories will be public too.`), empty and hidden otherwise,
     kept mounted so choosing Public announces it (as §10.8).
  3. `EngagementChoice` (default marked; in a space `A tracker in a space
     can't be liked or replied to.`).
  4. `FolderChoice` (§10.4 step 6, legend `Areas`): its `spaceKind` is
     where it is headed (`.group` with a group chosen, `.personal` for A
     private space, Just you, nil for public) and `partWritable` whether
     an area's private part can be written: `store.privatePartSpace()`, or
     the personal space Create will make (spaces work here, online, none
     yet: 01 `spaceUri.buildSpaceUri(did, SPACE_TYPES.personal,
     PERSONAL_SKEY)`, built as `SpaceURI.build(authority: did, type:
     SpaceType.personal.nsid, skey: personalSkey)`; 02's
     `personalSpaceOf(did)`; nil, as the JS's null for a missing DID,
     when the DID doesn't validate: then `partWritable` is false, settled
     by the fold), so a
     tracker headed for your private space can pick areas before the space
     exists.
- **One page** (`/trackers/new/all`, `OnePage`): title `Everything on one
  page`; sections `What it tracks` (the kind grid, and for A workout the
  `Sport` grid under it), and once a kind is chosen (a workout: once its
  sport is) `Details` (with emoji and areas), `How you log it` (without "How
  it's logged"; for Books or Films only 14's `LibraryDraftFields`, §11.4),
  `Goal` (not a project), `Check-ins`, `Who can see it`
  (visibility and who can like and reply; no `ColumnsFollowNote`: the
  column cards are on the same page and read the choice as it changes). A yes or no gets its habit goal as
  soon as it is chosen here. Blocker with nothing chosen: `Pick what it
  tracks to continue` (it wins over any other blocker while no kind is
  chosen); a workout with no sport `Pick a sport to continue`.

### 11.6 How it will look (`Preview.jsx`; `previewModel`, `autoPreviewTile`, `useTrackerSettingsPreview`)

The iPad rail (and the settings rail): heading `How it will look`.

- No kind yet: `Pick a kind to see it in a check-in, in your list and on
  your board.`
- Otherwise three captioned parts (`In the check-in`, `In your list`, `On
  your board`), drawn inert (`.allowsHitTesting(false)`,
  `.accessibilityHidden(true)`) and described by one sentence for VoiceOver:
  `{Name}. In the check-in it asks: {question} In your list: {subtitle}. On
  your board: {board}.` (`Your tracker` when unnamed); in settings, when the
  row has metric lines (§10.3's `details`), `Under it: {lines}.` goes
  between the list and the board, each line `{label} {text}` (+ `,
  {target}`), joined with `; `, then the `and {n} more` words
  (`detailWords`, module-private). Vector (node, `s3.mjs`, Ride, `--variant
  metrics`): `Under it: This week’s distance 57.50 km, at least 60 km;
  Longest ride 44.30 km; Speed 22.5 km/h, at least 25 km/h; and 1 more.`
  1. **The check-in card** (skipped when no check-in can ask): the label's
     solid, radius 28, padding 18/20: head (the emoji, a 16 pt mark, on a
     30 pt white circle, as on the check-in's own card, D-37; the name,
     `Preview` badge on D8), the question (the prompt or the worded
     stand-in), and the input by kind: an amount `0` at its precision
     (`0`, `0.0`, `0.00`) or a count `0`, + unit and up to two quick picks
     (`5 km`, `10 km`); yes/no `Yes` · `No, not today`; a rating its words
     (or numbers; at most 10); a timer `0:00` and `▸ Start`;
     a line `Write a line`; pick a word, a form, a game, a project their
     first items, else `Your words go here`, `Your columns go here`, `Your
     scores go here`, `Your steps go here`. In settings the card opens on
     tonight's figure (`cardValue`; a measured amount's at its unit's
     places). A workout's card is a form's with its sport's question and
     its columns that are on, in order (`s2.mjs`: Run `Did you run
     today?`, `Distance`, `Moving time`, `Elevation gain`, `Average heart
     rate`; Swim `Did you swim today?`, `Distance`, `Moving time`).
  2. **The list row** (`TrackerRow`): subtitle in settings the real
     `rowReading`; in New tracker from another app the preview's
     (`{2 posts} today · automatic`); else the goal line or `No goal yet` (a
     project: `{n} steps`, `{d} of {n} steps done`, `No steps yet`); the
     action `Done` (a toggle), `+{step}`, `Log`, `Rate`, `Start`, `Open`
     (a workout `Log`; Books `Add`, Films `Log`, P10, both as tinted
     words). In settings the row draws its metric lines under it
     (`details`, §2.5's look; with them the row keeps 7 pt above and
     below).
  3. **The board tile**: in settings the real `tileModel`; from another app
     `autoPreviewTile` (value today, note `Today. {12 posts} in the last 7
     days` or `Today, its first day`, bars); else placeholders: yes/no `0`
     `day streak` (empty day boxes); count `0` `{glasses} today` (a ring
     against the day's target, else bars); amount `0` at its precision
     (`0`, `0.0`, …) + `{km} this week`;
     from another app before a preview `Fills in once it’s made`; Books
     and Films `Fills in once it’s made` with no chart (05's
     `previewModel`: they have no connection preview in New tracker, only
     From another app does); rating
     `–` `this week` (line); timer `0m` `this week`; notes `Nothing written
     yet`; form `0` `this week` (`No rows yet`); a workout `0` `{km} this
     week` with bars (its sport's distance unit on the owner's system:
     `km`, a swim's or a row's `m`; imperial `mi`, `yd`; `s2.mjs`); in
     settings a workout whose routes are on draws its newest route in the
     tile's session chart (`RouteFigureView(size: .md, tone: .tint)`, §4.4,
     §7.12) in place of the rows; game `0` `played`; project
     `{d}` `of {n} steps` (step boxes), and with no steps yet the board's
     own empty tile: no figure, no boxes, the note `No steps yet` (vectors,
     node: Kitchen reno's draft → `{ value: "5", unit: "of 9 steps", chart:
     "steps", steps: 9, done: 5 }`; with its steps removed → `{ value: "",
     unit: "", note: "No steps yet", chart: "none" }`).

Books and Films in New tracker (P10; no artboard): no check-in card (none
can ask), the row `No goal yet` (or the goal's line) with `Add` / `Log`,
the tile `Fills in once it’s made`, and the sentence `Books. In your list:
No goal yet. On your board: Fills in once it’s made.` (Films the same with
`Films.`). Vectors (Node 22, `TZ=Europe/London`; scratch
`12b/preview.mjs` over 05's `previewModel`; check-library.mjs line 360
asserts the action and the chart): Books' draft → row `{ subtitle: "No
goal yet", action: "Add" }`, tile `{ value: "", unit: "", note: "Fills in
once it’s made", chart: "none" }`, card `{ kind: "auto", source:
"Bookhive books" }` (not drawn); Films' → action `Log`, card source
`Popfeed diary`. A tracker's settings draw the real row and tile (§2.5,
§4.4).

### 11.7 Create (`useCreateTracker.create`, `useTrackerDraft.submit`)

1. A blocker toasts it and stops.
2. In a space: the chosen group, else your personal space; with none yet,
   offline toasts (error) `You're offline. A private space is made the first
   time you use one, so try again when you're back.`, online
   `SpaceStore.ensurePersonalSpace()` (NET; its own failure toast).
   Not in a space, a form with a column kept in A private space (05
   `trackerForm.privateColumns(draft)` non-empty) and no personal space
   yet: `readyPrivateSpace(true, online:)` (§10.11: the offline toast, the
   `Private spaces aren’t available here, so no column can be made
   private.` toast, or the space made), and nothing is written when it
   can't be.
3. Offline with `Bring in past history` ticked (for Books and Films,
   `Count the books you’ve already finished` / `Count the films already in
   your diary`, the same `connectionBackfill`): the import is deferred.
4. `store.createTracker(substrate, buildFields(draft), space:)` with
   `visibility` only when chosen (else the account default is stamped, D-6);
   a health tracker's is always chosen (`create` is `.blocked` without it, D-35).
   A connection, a library's too, then runs `backfillWithFeedback` (toast
   `Bringing in past history…`) or `refreshConnection`. The create state's
   `auto` is 05's `TrackerForm.logsItself(kind:
   TrackerForm.kindOf(draft))` (from another app, Books, Films), which
   blocks check-ins (§11.5) and draws no check-in card. A Books or Films
   tracker is never made in a space (its `spaces` is nil, §11.5).
5. Its areas when it can join one (08 `areas.canJoinArea(t, partSpace:
   store.privatePartSpace())`: a public tracker, or one made in your
   private space where an area's part can be written, never one in a
   group's space): each picked area's `toggleFolderMember` and a new area
   (`createFolder`), both through the area's split (a private member is
   kept in the area's part, never the public folder); then, not in a
   space, the check-ins that ask for it (`toggleCheckinTracker`, fire and
   forget; never for one that logs itself).
6. Toast `{name} is ready.` or, with an import deferred, `{name} is ready.
   Bring in past history from its settings once you’re back online.` (`Your
   tracker` when nameless; Books and Films name their own button: `Count the
   books you’ve already finished from its settings …`);
   dismiss the cover and open the new tracker's page on the Trackers tab
   (replacing, so Back lands on Trackers), carrying the toast's id
   (`openTracker(uri, madeToast:)`, §1.2). Haptic `.success`. If the server
   then refuses the create for good, the page says `This tracker wasn’t
   saved` (§7.1) and takes this toast down, and the store's dropped-write
   toast leaves it out (it was claimed).

*From Apple Health* (25 §3.2) goes through 25's link sheet before step 4: its
confirmation, Apple's sheet and `How far back?` (26 §1). Nothing is made until
that sheet is answered, and nothing if it is put away.

### 11.8 Accessibility

- One `h1` per step (the step title), which takes VoiceOver focus after a
  step change (§11.2); the FocusBar's progress is a progress element with
  `Step {n} of 4`; the step list (label `Steps`) marks the current step
  `.isSelected`; a done step is a button named `{title}: {value}. Change
  it` (10's `StepList`, unchanged since the specs were written; this file
  said `{title}, {value}`), and a step's number reads `Step {n}` (`Step {n},
  done`) before its title.
- Kind cards are radio buttons (`.isSelected`), labelled `{title},
  {description}`; sport cards are radio buttons labelled by their word
  (`Run`), in a group named `Sport`; a column's and Routes' choice cards
  likewise, in groups named `Who can see it` and `Routes`.
- Steppers are adjustable (`.accessibilityAdjustableAction`) with their
  nudge labels as hints; segmented radios are pickers.
- Errors are announced; the foot's reason line is a status, always
  mounted.

---

## 12. Native additions in this slice, hook points, known issues and open questions

### 12.1 Native additions (iOS idioms, no new copy unless quoted)

| Where | Addition |
|---|---|
| Trackers list | `.refreshable` (`store.refresh()`); `.searchable(text:isPresented:)` driven by the search button; row `.swipeActions` (the one-tap action; `Log` for toggles and counters) and `.contextMenu` (`Open {name}`, `Log`, `Edit`) with a tile preview; for a Books or Films tracker the menu's `Log` is its foot's `Add a book` / `Log a film`, opening 14's sheet (§7.4) |
| Board | tiles get `.contextMenu` (`Open {name}`, `Log`, `Edit`) and `.hoverEffect(.lift)` on iPad; the inspector is the native `.inspector` (a trailing column on iPad); Command-click a tile opens its page |
| An area's Edit, Arrange, and Change the order on categories and steps | drag to reorder, beside the Move up / Move down buttons, with the same announcements; the moves are accessibility actions on the row too, but on Arrange |
| Import from a file | `.fileImporter` with GPX and FIT types and multiple selection (§7.13); the reading off the main actor; Files, iCloud Drive and other providers come for free |
| Tracker page | the solid hero under a transparent navigation bar; the foot as a bottom safe-area bar with the tab bar hidden; history rows swipe to `Delete` / `Edit`; month grid swipe and adjustable action; photo viewer paging with pinch to zoom |
| Timer | a Live Activity and Dynamic Island for the running clock, a Control Center control and a widget to Start / Stop (owned by the App Intents port file; they call `ClockActions`) |
| Game | the idle timer disabled while scoring (the web's wake lock) |
| Settings | ⌘S saves; `.navigationBarBackButtonHidden(dirty)` + the leave question; export through `ShareLink`; the Metrics list in `List` edit mode with drag to reorder, keeping Move up / Move down as accessibility actions with the same announcement (§10.6.1); the Measures, Unit and Sport selects as `Picker`s in a `Menu` |
| New tracker | `fullScreenCover` with `.interactiveDismissDisabled(hasDraft)`; Return submits the step; ⌘. / Esc cancels; the Sport grid scrolled into view with `ScrollViewReader` as it appears (§11.3) |
| Everywhere | `.sensoryFeedback` (`.success` when a toggle is done or a tracker is made, `.impact(.light)` on a step or quick pick, `.selection` on a cricket mark), honouring `preferences.haptics` |

### 12.2 Hook points for the three native-only features (proposals: the owning port files decide)

These screens are where Apple Health, Shortcuts/Siri and Apple's on-device
models surface; the wording below is a proposal in the spec §7 voice, not
web copy.

- **Apple Health** (read Health into a tracker, write a tracker into
  Health):
  - New tracker step 1: Health is a second "logs itself" source beside
    `From another app`, e.g. a wide card `From Apple Health` / `Logs itself
    from steps, sleep or workouts`, or a group of sources at the top of
    `Where it counts from`. It produces a number tracker (or a time tracker
    for sleep and mindful minutes) whose entries are written with `auto:
    true` through the same store paths as a connection
    (`syncConnectedTracker`-style reconcile, deterministic day rkeys), so
    every screen here already reads it (`· automatic`, the `Counts` row,
    no hand logging).
  - Settings: a section after `From another app`, e.g. `Apple Health`,
    with `Read from Health` (the Health type and how it adds up) and `Save
    to Health` (write each log as a Health sample), each saying who can see
    the data in one sentence. Health authorisation is per device: keep the
    choice on the device (like check-in times, D-1) or in a new optional
    field; writing the Health type into a public record publishes that you
    track it.
  - The tracker page's `Counts` row would read `Apple Health · Steps`.
  - Open questions for the owner: is a Health-read tracker connectable to
    check-ins (today a tracker that logs itself is never asked)? Which
    Health types map to which kinds? What happens on a second device with
    no Health access (it must not delete the auto entries the first device
    wrote)?
  - 25 §7 lists every hook into these screens; this file carries its
    C-231 (History's Edit and the export start from the stored row,
    §7.5, §10.10) and C-233 (a workout's settings Save opens the link
    sheet, §10.11). Only the active account reads, saves and copies
    (25's C-236, P9.1).
- **App Intents, Shortcuts and Siri**: entity `TrackerEntity` (from
  `store.trackers`, live only) with queries by name; intents that mirror
  this slice's one-tap actions and use the same store calls and toast words
  as the result dialog: "Log {amount} to {tracker}" (`logNumber` with
  `presetWrite`'s sum-goal rule), "Mark {tracker} done" (`tapToggle`), "Add
  one to {tracker}" (`stepCounter`), "Start {timer}" (`ClockActions.start`,
  using `ArmedClock` when no timer is named) and "Stop the clock"
  (`ClockActions.stop`: `Logged 1h 06m of Reading`), "Add a note to
  {tracker}" (`addListEntry`), "Open {tracker}" (`openTracker`), "New
  tracker" (`openCreate`), all acting as the account the app is in (03
  §2.2a's active pointer; 21's C-222: an id of another account's
  tracker is refused, `IntentFailure.otherAccount`).
  Refusals reuse `refusalFor` (`{name} is
  archived. Unarchive it to log again.`, `{name} logs itself from {source},
  so there’s nothing to log by hand.`, and Books' and Films' own, §7.5). `AppShortcutsProvider` phrases are
  the App Intents port file's.
- **Apple Intelligence (Foundation Models, on device)**: natural hook points
  are New tracker's idea search (turn "drink more water" into a draft:
  kind, unit, a goal; falling back to `searchIdeas` when the model is
  unavailable), wording a check-in question from the name (the `What the
  check-in asks` placeholder), and a plain-words summary of a tracker's week
  on its page. Any generated text must follow spec §7 (no exclamation
  marks, no em dashes, units after values) and is a suggestion the person
  accepts, never written to a record unasked.

### 12.3 Known issues and decisions to carry

1. **Artboard vs build copy** (the build's words are specified above; ask
   the owner before changing): D6's foot `Log a run` vs the build's `Log
   {name}` ("Log Run"), now decided by the owner for the build's words
   (2026-10-20, spec §5); D6's month meta `47.6 km · 7 runs` vs `47.6 km · 7
   days`; D5 draws `Arrange` on the default board, the build offers it only
   on custom boards; D10's `Leave both off to log it yourself.` vs the
   build's `Not in a check-in` row; D4 shows `Grouped by check-in ⌄` on the
   phone and the build matches.
2. **Apostrophes**: a few build strings still use a straight `'` where most
   use `’` (`Someone else's tracker`, `It's archived, so…`, `What you've set
   up so far isn't kept.` (New group and New challenge have the curly
   one), the settings leave and removal sheets, `A project's goal is …`,
   and the connection lines). The P6.18 state words are curly now (`Your
   trackers didn’t load`, `This tracker isn’t on this device yet`, `This
   tracker can’t be shown`). Recommend normalising every user-visible
   string to `’` in the port; the check scripts compare text, so record the
   change.
3. **D-8 is decided** (owner, 2026-10-20): every space surface shows
   `SpaceCopy.notEncrypted` verbatim from one constant, now `A space limits
   who can ask for the data. It isn’t encrypted: the server that hosts your
   account, and any app you sign in to, can still read it.`
4. **Space time trackers**: a clock on a space tracker must stay on the
   device (`isLocalClock`, the line `only on this device`), because the
   timer singleton is public (data-map §2.8). Projects in a space must not
   be rewritten into the public repo (data-map §2.12). Keep both store
   guards in the port.
5. **Charts of space trackers** are refused (`chartRefusal`), widgets live in
   the public repo; the store also refuses (`createWidget` → nil + toast).
6. **Game challenges** are excluded (data-map §2.14); nothing in this slice
   offers a game to a challenge.
7. **`useArmedClock`** has no caller in the web build; port its logic to
   TrackerKit for intents and the widget, not as a screen.
8. **The board's week select** only offers this week and last week; the
   inspector always shows this week.
9. **Unsaved settings on a tab switch**: the web asks; natively the page
   stays alive in its tab, so it does not (documented in §10.11). An
   account change empties that tab too (P9.1, §1.6): it asks first
   (I-79, settled at (b), §10.11).
10. **Folders in a space**: never offered; a group descriptor folder is never
    drawn as a folder or an area (08's `isAreaFolder`), never opened or
    offered.
11. **D-22, signed out** (ruling for iOS: the port follows D-22): a
    tracker's page and its `/history` render read only (§9.4); a board, a
    folder, `…/log`, `…/edit`, New tracker and the `/space/…` form stay
    behind the sign-in. Reached only by a link the app receives (I-7), so
    built after the signed-in screens.
12. **A failed load is never read as gone** (P6.18): every absence in this
    slice (a tracker at its link, a linked board, a tracker's settings,
    your copy for Track this too) waits for `missingState == .gone` or
    `ownRecordsState == .known`; until then it waits, or says it didn't
    load with Try again, or (offline) what it needs (§1.5).
13. **Settings sections and motion**: the web draws no transition between
    `…/edit` and `…/edit/<section>` (one screen, spec §3.5); natively a
    section is its own stack entry (§10.1), so the system push stands. The
    List | Board switch never moves (§1.3), as on the web.
14. **Phase 8 screens have no artboard** (P8.1 to P8.7): the area page and
    New area (§3), metric tiles (§7.11), a workout's head, Best and route
    (§7.6, §8.7, §7.12), History's route thumbnails and private-columns
    line (§7.5), the import sheet (§7.13) and someone else's metric tiles
    (§9.3) are specified from the JSX and spec.md §6; so are the settings'
    and New tracker's Phase 8 parts (part 2 of the 2026-12-16 update):
    Measures and a measured Unit (§10.5, §10.5.3), Sport (§10.4, §11.3),
    the Areas choice (§10.4), a column's Who can see it (§10.5.3), the
    workout editor and Routes (§10.5.6), the Metrics section (§10.6.1),
    the columns-follow line (§10.8, §11.5), the export's private notes
    (§10.10) and the stops-counting words (§10.11); shoot them against
    the web build, not an artboard. Spec §10.29 leaves the area heading's
    resting underline open (the web shows it on hover only); §10.30 leaves
    heart rate starting Public open; §10.31 records that an imported
    workout scores the automatic XP weight (no screen here reads it).
    P9.2 and P9.3 (D-30) have none either: the head's `Since` label, mark
    and pace note (§7.2, §7.6), Pace and Checkpoints with Start again and
    Add (§7.14), the pace on a row and a tile (§2.5, §4.4) and in the
    inspector (§4.6), the plan's fields (§10.6, "The plan"), the
    checkpoint blockers (§10.11, §11.5) and the Goal row's span on
    someone else's page (§9.3) follow the JSX and spec.md §6 "Pace toward
    a goal" and §7 "Pace words"; the harness's `--variant pace` shots
    (`detail:Books`, `detail:Sketchbook`, `detail:Films`,
    `settings:Books/goal` and `detail:Run`, shot as `tracker-books-pace`,
    `tracker-sketchbook-pace`, `tracker-films-pace`,
    `tracker-books-edit-goal-pace` and `tracker-run-pace`, Run's weekly
    total drawing no pace, check-preview-social.mjs line 2152;
    plus `/trackers` and `/trackers/board` for the rows and tiles) stand
    in, never with
    `--variant library` (its Books and Films share the names). Spec
    §10.33 leaves open: someone else's tracker and the public page showing
    neither pace nor checkpoints (§9.3, §9.4), the mark and every pace word
    waiting on an owner review, At this rate read as the rate since the
    start, and a missed checkpoint re-anchoring the line; the port follows
    the web on each.
    P10 (D-31) has none either: New tracker's Books and Films kinds and
    the past switch (§11.3, §11.4, §11.6), the library page's head, foot
    and `Kept in` row (§7.2, §7.3, §7.6, §7.3.2), the shelf in History's
    place in the iPad rail (§7.2, §7.5), the row, the tile and the one tap
    (§2.5, §4.4) and settings' From another app (§10.9) follow the JSX and
    spec.md §6 "Books and films"; the shelf, the diary and the sheets are
    14's, and 14 §10 says the same of them. Shoot them against the
    harness's `--variant library` (`detail:Books`, `detail:Films`,
    `settings:Books`, shot as `tracker-books-library`,
    `tracker-films-library` and so on; `/trackers` and `/trackers/board`
    for the rows and tiles; `/trackers/new` with `--click "Books"` for the
    kind), never with `--variant pace` (scripts/preview/README.md line
    1648). Spec §10.34 leaves open TMDB posters, Popfeed's shows and
    books, a book reaching Friends only as a count, Bookhive's catalogue
    only, and reading the shelf each time; none changes a screen here.
    The scroll edges (spec §5, §10.35; not drawn) on this slice's screens
    are 10 §6.5's, placed in §7.2, §8.4, §10.3 and §11.2.
15. **Someone else's area has no page** (D-27): its permalink opens their
    profile (§3.3). Signed out, the area link is the sign-in (D-22).
16. **No map under a route** (D-28 decision 3): the route is a line in the
    tracker's colour on the page's surface; MapKit is not used, since a
    map fetches tiles and names places.
17. **A private value never on someone else's page** (P8.3): a metric
    reading a private column has no tile there, and its rows are read
    without private values (§9.3); the owner's own screens wait for the
    parts or say they aren't available here, never a figure of nothing
    (architecture rule 9).
18. **Your private space is made on demand, never by the store** (P8.3,
    P8.6): settings' Save (a column newly private, routes newly private)
    and Create (a form with a private column) call `readyPrivateSpace`
    first and write nothing when it can't be made (offline, or spaces not
    working here), each with its own toast (§10.11, §11.7). Keep that
    order: a private value must never be written public while the space is
    missing. `PRIVATE_SPACE_OFFLINE` still has straight apostrophes
    (`You're`, `you're`; item 2).
19. **A metric is never dropped silently** (D-26): a Save that removes a
    column, total or category a stored metric reads keeps the metric (its
    row says what is wrong) and the removal sheet names it (`… stops
    counting.`, §10.11); connecting a measured amount re-writes its value
    metrics' targets with the goal (§10.9).
20. **The not-encrypted sentence beside every private offer** (D-8): a
    column's `A private space` card carries `SpaceCopy.notEncrypted`
    chosen or not, Routes' `A private space` card always, and an area's
    lock line on its page; the Areas note for a tracker in your private
    space says the area's name is public (§10.4). Never call a space
    encrypted.

### 12.4 Open questions for the coordinator

Three, from P10 (D-31; web `7ad3c23`). The port follows the web on each
until the owner says otherwise; none blocks a build step.

- **Someone else's Books or Films tracker** (§9.3, §9.4): `RemoteTracker`
  reads it as an amount, `What it tracks` · `An amount`, with no `Kept
  in` row and no shelf or diary (the owner's records are public in their
  app, but the page doesn't read them), signed in and signed out.
- **Track this too copies the connection** (§9.3): `foreignCopy` keeps it
  and `copyTracker` re-stamps it, so a copy of someone's Books tracker is
  a Books tracker of your own, counting your own Bookhive shelf from now,
  its past only when you ask in its settings.
- **A hand-built connection that matches a library's** (§10.9; 14 §11):
  with no flag in its record, it is Books or Films everywhere once made. New
  tracker keeps From another app's form until then (00 C-256).

Closed since this file was written:

- The iPad List | Board switch (header or toolbar) and a phone tile's
  long-press: 00 C-64 (keep `Segmented` in the header; a tile tap opens the
  page, where the panel's content is, and a held tile's context menu has Open,
  Log and Edit over the tile itself; only a list row's has a preview).
- Health-backed trackers (§12.2): specified by 25 (00 C-95); §12.2's Health
  bullets are 25's to word.

---

## 13. Logic that belongs in TrackerKit (pure, unit-testable)

Port each module with its behaviour unchanged (fix only bugs the data map
names), every function taking `now: Date` where the web passes one, and
every user-visible string produced here so the view never composes copy.
Port the check scripts as XCTest suites over the same fixtures:
`scripts/check-trackers.mjs` (board groups, tiles, row readings, the page
models), `check-tracker-form.mjs` (the form, steps, settings patch, locks,
preview), `check-tracker-models.mjs`, `check-timeprojgame.mjs` (time,
projects, games), `check-journalboard.mjs` (journal, dashboards),
`check-connection.mjs`, `check-sharing.mjs`, `check-spaces.mjs`,
`check-glyphs.mjs`; and, for Phase 8, the suites the util specs own:
`check-areas` (08), `check-metrics` and `check-units` (07),
`check-private-fields` (08), `check-workouts`, `check-routes` and
`check-workout-import` (09); `check-trackers` now also pins the workout
page models, `figureSpec`, `metricTiles`, `metricYields`, `formBests`,
`workoutBestRows`, `privateHistoryNote` and `metricLines`; and, for P9.2
and P9.3 (D-30), 04's `check-goal-pace` (its page parts are 05's:
`heroModel`'s mark and note, `goalPlanSections`, `paceClause`,
`paceReading`, `planFigureSpec`), `check-trackers`' group "pace on the
rows and the tiles, and a total counting from its start (D-30)" and
`check-tracker-form`'s plan groups (§10.6); for P10 (D-31), 14's
`check-library` (its head group, line 325, in 14's `LibraryTests`; its
row, tile, one tap and preview group, line 360, in 05's suites, listed
in 14 §5.6).

| TrackerKit module | Port of | What it gives the views |
|---|---|---|
| `Trackers/BoardGroups.swift` | `utils/boardGroups.js`, `utils/trackers.js` | `checkinGroups`, `folderGroups` (at `ddecb23` with `parts:`, `privateRead:`, `partsLoading:` and the area words, §2.4), `filterGroups`, `countTrackers`, `folderPickList`, `folderMembersToSave`, `moveMember`, `isSpaceDescriptor`, `trackerFolders`, `groupTracks`, `archivedTracks`, `matchesQuery`; the group titles and metas |
| `Trackers/OneTap.swift` | `utils/oneTap.js` (+ `TrackerListRow.sheetWord`) | `oneTapFor(tracker, entries, running)`, in Swift `OneTap.action(for:entries:running:now:cal:)` (05 §2.17, 00 §5's name table) → action, label, accessibility label, done, pressed, step; the sheet word (`Pick`, `Note`, `Rate`, `Log`); at `7ad3c23` (P10, D-31) the `library` action, after the archived check and before a connected tracker's none: Books `Add` / `Add a book to {name}`, Films `Log` / `Log a film in {name}` (§2.5, through 14's `Library.libraryOf`) |
| `Trackers/BoardTiles.swift` | `utils/boardTiles.js` | `boardWeek`, `tileModel` (kind, value, unit, meta, metaShort, note, deskNote, caption, chart props, action, summary, compact; a workout's `session` tile with `chart.route`, §4.4), `rowReading` (a workout's `workoutRowWords`), `metricLines` (§2.5); the day letters and long names; at `7ad3c23` (05 §2.13.1, §2.13.2) a tile's and a row's pace (`paceClause` through `TrackerPage`: ` to go` gains `, {pace}`, else the note or caption, the summary too; a row's ` · {pace}` before ` · automatic`; §2.5, §4.4); at `7ad3c23` (P10, D-31) a Books or Films tracker with no goal: `tileModel` spreads 14's `Library.libraryTile` over its base and `rowReading` returns 14's `Library.libraryRowWords`, and ` · automatic` is never added for a library (§2.5, §4.4) |
| `Trackers/TrackerPage.swift` | `utils/trackerPage.js` | `visibilityOf`, `inSpace`, `sourceName`, `goalRowWords`, `askedIn`, `foreignCopy`, `listWords`, `latestPerDay`, `goalScopeOf`, `scopeWords`, `heroModel`, `monthModel` (+ `monthMeta`; `""` when nothing was ever logged), `shiftMonth`, `weekStats`, `rowWords`, `historyItems` (each item now also carries `at`; at `ddecb23` a workout's one-line reading, `Imported` for an `auto` workout row, and `route`), `mainAction` (a workout's `Log a {run}`, `Same again: {day}’s {run}`); and, at HEAD, `missingState` (`MissingState`: `.wait`, `.offline`, `.failed`, `.gone`) and `remoteReadFailure` (`.missing` / `.failed`), both 05's; at `ddecb23` (all 05's): `figureSpec`, `metricTiles`, `metricYields`, `formBests`, `workoutWeek`, `workoutRowWords`, `workoutBestRows`, `latestRoute`, `privateHistoryNote`; at `7ad3c23` (all 05's, §2.5.2, §2.5.14; P9.2, D-30): `heroModel`'s `Since {day}` label, pace note and `progress.mark`, `goalFigureWords`, `headCarriesGoal`, `planFigureSpec`, `paceClause`, `paceReading`, `goalPlanSections` (§7.6, §7.14, §2.5, §4.4), and `goalRowWords` ending with its span (04's `goalClause`, §2.10; Swift `TrackerPage.goalRowWords(_:now:cal:locale:viewer:)`, 05 §2.5.1, no default `now`, §7.3.2, §7.14, §9.3); at `7ad3c23` (P10, D-31) `heroModel` returns 14's `Library.libraryHero` for a Books or Films tracker with no goal (§7.6), and `mainAction` gives a library `{ main: .library(label:), quick: nil, reason: "" }` (the label `Add a book` or `Log a film`) after the archived check (§7.4) |
| `Trackers/OwnRecords.swift` (05, `Util/Trackers/OwnRecords.swift`) | `utils/ownRecords.js` | `ownRecordsState(store, online:)` → `.known`, `.wait`, `.offline`, `.failed` (§9.3's Track this too) |
| `Trackers/LoadNotice.swift` (12, `Util/Trackers/LoadNotice.swift`) | `screens/shared/LoadNotice.jsx#loadNotice` | `LoadNotice.make(_:total:online:stale:) -> LoadNotice?` over 05's `LoadFacts` (§1.5, with its vectors) |
| `Trackers/LineBreaks.swift` (12, `Util/Trackers/LineBreaks.swift`, proposed at `ddecb23`) | `tracker/MetricTiles.jsx#keepUnit`, `tracker/History.jsx#keepParts` (both module-private) | `keepUnit(_:)` (the last space before the last word becomes U+00A0, so a unit never wraps alone: `All time · at least 10 km` → `All time · at least 10\u{a0}km`) and `keepParts(_:)` (every space inside each ` · `-separated part becomes U+00A0: `10.2 km · 52:10 · 5:07 /km` → `10.2\u{a0}km · 52:10 · 5:07\u{a0}/km`); `keepUnit` passes nil and `""` through, `keepParts` is only called on a non-empty reading; suite `LineBreaksTests` (§7.5, §7.11) |
| `Trackers/TrackerPageLog.swift` | `utils/trackerPageLog.js` (shared with the log sheet, file 11) | `refusalFor`, `loggableTrackers`, `logDateFor`, `presetWrite`, `logLabel`, `privacyFor`, `longDay`, `columnPrivacyNote` (§7.3.2) |
| `Trackers/EntryActions.swift` | `utils/entryActions.js` | `editTargetFor`, `deleteActionFor`, `photoCount`, `deletedWords`, `deleteEntry` (an entry with photos is refused, `false` and nothing written, unless a confirm is passed and answers true; store calls injected as a `@MainActor protocol EntryDeleteActions` (05's name; `TrackerStore` is `@MainActor`, so a nonisolated protocol would not let it conform under Swift 6 strict concurrency); the photo confirm as a `@MainActor (Int) async -> Bool` closure; the toast as `(String, ToastKind, ttl, ToastAction?) -> Void`; it toasts `Entry deleted` (info, 6 s, `Undo` → `restoreEntry`) or, with photos and no Undo, `Entry and its photo deleted` / `Entry and its {n} photos deleted` (info, default ttl); a number entry is cleared by date (`clearDay(t, date)`), every other by rkey), `liveEntryFor`, `readingOf` |
| `Time/TimeTracking.swift`, `Time/Clock.swift` | `utils/timeTracking.js`, `utils/clock.js`, the clock toasts of `useTrackerClock`/`useArmedClock` | `weekEntries`, `weekByCategory`, `todaySessions`, `clockModel`, `stopWords`, `categoryChoices`, `startCategory`, `segmentsFit`, `liveConflicts`, `conflictChoice`, `categoryIssues`, `renameCategory`, `removeCategory`, `restoreCategory`, `moveCategory`, `canAddCategory`, `NO_CATEGORY`; `elapsedSeconds`, `timeTrackers`, `armedClockTracker`, `LastClockStore` (per DID), `lastCategoryFor`, `ClockWords.stopped/startedOver` |
| `Lists/Journal.swift` | `utils/journal.js` | `JOURNAL_LIMITS`, `JOURNAL_PAGE`, `newestEntries`, `dayHeading(date, now, locale)`, `photosOf`, `entryName`, `journalItem`, `journalDays`, `photoLabel`, `photoName`, `stepPhoto`, `keptPhotos`, `photoRoom`, `imagesForEdit`, `composerBlocker`, `choiceOptions`, `SPACE_PHOTOS`, `deleteEntryWords`, `savedWords` |
| `Projects/ProjectSteps.swift`, `Projects/Project.swift`, `Pace.swift` | `utils/projectSteps.js`, `utils/project.js`, `utils/pace.js` | `resolveMilestones` (at `ddecb23` with `partsState:`: a step whose goal reads a private column carries `held`, §8.3), `stepsInOrder`, `linkedNote` (the `held: .unavailable` line), `projectProgress` (`partsState:` too), `clampStepTitle` (graphemes and UTF-8 bytes), `canLinkFrom`, `linkCandidates`, `linkedLine`, `stepNote`, `stepsModel`, `stepsMeta`, `finishByWords`, `paceLine`, the draft edits (`addStep`, `renameStep`, `removeStep`, `restoreStep`, `moveStep`, `linkStep`, `linkedTitle`, `untitled`), `projectPace` |
| `Games/Game.swift`, `Games/GameScorecard.swift`, `Games/Cricket.swift`, `Games/CricketTurn.swift` | `utils/game.js`, `utils/gameScorecard.js`, `utils/cricket.js`, `hooks/useCricketTurn.js` | `liveMatchRkey`, `RESULT_WORD`, `resultModeOf`, `scoreWord`, `recordLine`, `matchReading`, `matchWho`, `derivedResult`, `endButton`, `matchRecord`; `RESULTS`, `resultModes`, `isVersus`, `isCricket`, `roundFieldsOf`, `blankRound`, `parseNumber`, `roundFromDraft`, `roundErrors`, `roundToDraft`, `sideWords`, `roundRows`, `matchTotals`, `totalUnit`, `cricketTurnWords`, `marksWords`, `cricketGrid`, `pendingWords`, `recordRows`, `headToHeadRows`, `recentOpponents`, `matchHead`, `oppName`, `gameLocks`, `scoreFieldOptions`, `draftResultMode`, `restoreRoundOps`; `cricketState`, `deriveCricketResult`, `cricketDecided`, `markGlyph`; the turn as a value type (`bump`, `clear`, `commit` → field values and the thrower swap) |
| `Datasets/Dataset.swift`, `Datasets/Rollup.swift` | `utils/dataset.js`, `analytics.parseRollupExpr/evalRollup` | `FIELD_TYPES`, `NUMERIC_FIELD_TYPES`, `MEASURE_FIELD_TYPES`, `lastSession`, `bestByName`, `bestPerField`, `namingField`, `fieldDisplay`, `fieldFigure`, `fieldHead`, `serializeFields`, `fieldsToRows`, `rollupsToRows`, `serializeRollups`, `numericFieldKeys`, `slug`, `isValidExpr`, the whitelisted shunting-yard parser (no `NSExpression`) |
| `Boards/Dashboard.swift`, `Boards/Charts.swift` (`shareBoard.js` is 06's `Util/Social/Share/ShareBoard.swift`, one file, 00 §4.1; settled by the fold) | `utils/dashboard.js`, `utils/charts.js`, and 06's `ShareBoard` | `liveBoards`, `boardName`, `boardOptions`, `boardForKey`, `boardNameError`, `boardCharts`, `deleteBoardWords`, `moveChart`, `phoneSpans`, `placeChart`, `chartPickList`, `chartRefusal`, `chartKinds`, `RANGES`, `PERIODS`, `AGGREGATIONS`, `STATS`, `ratePeriod`, `statOptions`, `goalRate`, `rateFigure`, `hasGoalLine`, `defaultDraft`, `draftFromWidget`, `draftFields`, `sourceOptions`, `leadStat`, `lineGoalTop`, `barGoalTop`, `heatmapColumns`, `widgetTile` (takes `now`), `archivedChartable`, `widgetReadsPrivate` (§5.4); `CHARTABLE`, `datasetSources`, `chartableTrackers`, the widget model; 06's `ShareBoard.boardSharePayload`, `chartSharePayload` (both take `now`), called, not ported here |
| `Forms/TrackerForm.swift` | `utils/trackerForm.js` | `KINDS` (twelve at `7ad3c23`: `Books` and `Films` after `A game`, §11.3), `AUTO_KIND`, `kindById`, `kindOf` (a library's connection reads `books` or `films`), `pickKind` (a library through the module-private `pickLibrary`, §11.3), `logsItself` (`auto`, `books`, `films`), `pickSport`, `setSport`, `workoutColumnChoices`, `setWorkoutColumn`, `NOTE_STYLES`, `setNoteStyle`, `NUMBER_INPUTS`, `inputWords` (a library's `Kept in Bookhive` / `Kept in Popfeed`, §10.5), `precisionOptions`, `setPrecision`, `draftMeasure`, `columnMeasure`, `setMeasure`, `setMeasureUnit`, `setColumnMeasure`, `rescaleGoal`, `createBlocker` (`goal:`; a marked checkpoint last; a library in a space `Books and films can’t go in a private space`, §11.5), `settingsBlocker`, `CHECKPOINT_BLOCKER`, `checkpointBlocker` (P9.2: `Fix the marked checkpoint to continue`, `Fix the {n} marked checkpoints to continue`; §10.11, §11.5), `removedParts` (`{ columns, totals, metrics }`), `setColumns`, `setTotals`, `setPolarity`, `copyName`, `folderChoices`, `areaSpaceKind`, `AREA_CHOICE_NOTES`, `COLUMN_VISIBILITY`, `columnVisibilityChoice`, `pickColumnVisibility`, `COLUMN_UNAVAILABLE_NOTE`, `columnMovedNote`, `columnChoiceWords`, `privateColumns`, `columnsFollowingTracker`, `columnsFollowWords`, `ROUTE_CHOICES`, `ROUTE_PRIVATE_WORDS`, `ROUTES_UNAVAILABLE_NOTE`, `routePublicWords`, `routeChoice`, `setRoutes`, `routesMovedNote` (§10.4 to §10.11, §11.3 to §11.5), `STEPS`, `ONE_PAGE`, `stepForPath`, `pathForStep`, `stepBlocker` (the goal step's is `checkpointBlocker`), `reachableStep`, `stepValue`, `searchIdeas`, `draftFromIdea`, `ideaWords`, `shapeOf`, `questionFor`, `previewModel` (a library's row action `Add` / `Log` and tile `Fills in once it’s made` with no chart, §11.6), `autoPreviewTile`, `projectStepsWords`, `goalLineFor` (ending with the plan's span, 05 §2.3.12), `defaultGoal`, `VISIBILITY`, `checkinsWith`, `membershipToggles`, `checkinTitle`, `draftFromTracker`, `keepRowIds`, `locksFor`, `sameValue` (stable compare), `settingsPatch`, `previewTracker`, `draftChanged`, `checkinWhen`, `mergeMilestones` |
| `Forms/TrackerDraft.swift` | `utils/trackerDraft.js` | `EMPTY_DRAFT`, `buildFields` (the one producer of record fields), `blockerFor`, `applyPreset`, `presetFor`, `draftFromPreset`, `withConnection`, `withDefaultGoal`, `clampText` (06's `JSText.clampText(_:graphemes:bytes:)`, 00 §5), `cleanRating`, `cleanCategories`, `addCategory`, `clampCategory`, `emptyPreset`, `serializePresets`/`deserializePresets`, `namePlaceholder`, the limits (`MAX_RATING_LABELS`, `CATEGORY_MAX_CHARS`, `MAX_CATEGORIES`, …) |
| `Forms/TrackerSettings.swift` | `utils/trackerSettings.js` | `lockNote`, `goalScaleOf`, `goalPeriods` (→ the "Met 3 of the last 4 weeks." note), `categoryRows`, `goalEquals`, `plural` |
| `Forms/GoalForm.swift` (04, `Util/Goals/GoalForm.swift`) | `utils/goalForm.js` | `GOAL_KIND_WORDS`, `goalKindsFor`, `reachAggFor`, `defaultAgg`, `resolveBinding` and `bindingOptions` (a workout's count `Runs`; the JS's fourth argument is the `tracker`, in Swift `tracker: TrackerRef?` or C-183's `subject: WorkoutSubject?`, 04 §3.5), `bindingId`, `goalContext` (`spec:`, `measured`), `goalFormFrom`, `goalFromForm` (the read goal as third argument: a measured figure left as read keeps its stored value), `goalFormSignature`, `goalTargetSpan`, `goalFormPace`, `goalFormDuration`, and at `7ad3c23` (04 §2.9; P9.2, P9.3) `CHECKPOINT_NAME_MAX` 60, `formBuilds`, `formCanCountFrom`, `formCountsFrom`, `formStartDay`, `checkpointIssues` (Swift `checkpointIssues(_:_:now:)`, no `detail:`: it returns `[GoalPace.CheckpointIssue]`, each its `issue` and, with `order`, its `prior`, the JS's `{ detail: true }`; the plain list is `.map(\.issue)`; §10.6 "The plan" item 3), `nextCheckpoint`; the Goal section's stepper helpers are the screen file's, not this module's (04 §2.9): they are 12's, in `GoalFormState` (below) |
| `Connections/ConnectionForm.swift`, `Connections/Connection.swift` | `utils/connectionForm.js`, `utils/connection.js` (`knownSource`, `usualDateField`, `looksLikeNsid`, `countsRecords`, `unitFor`, `FILTER_OPS`, `deriveEntries`, `cleanConnection` live in `connection.js`), plus two exports of the screen file `ConnectionFields.jsx` (`autoUnitHint`, `CONNECTION_HONESTY`) | `KNOWN_SOURCES` (at `7ad3c23` with `Bookhive books` and `Popfeed diary`, §10.9), `knownSource`, `usualDateField`, `countsRecords`, `unitFor`, `FILTER_OPS`, `looksLikeNsid`, `sourceOf`, `sourceChoices`, `typedError`, `hiddenWhy`, `namePlaceholderFor`, `metricOptions`, `metricTitle`, `needsField`, `fieldChoices`, `dateChoices`, the condition editors, `conditionError`, `connectionBlocker`, `readyConnection`, `refineMeta`, `followUnit`, `withSource`, `withMetric`, `chooseSource`, `chooseMetric`, `editableConnection`, `previewFacts`, `previewWords`, `last7Label`, `connectOffer`, `sourceLocked`, `changesSource`, `definitionChanged`, `metricChanged`, `keptDays`, `shapeScale`, `recountWords`, `checkinStopWords`, `summaryRows`, `autoUnitHint`, `CONNECTION_HONESTY`, `deriveEntries`, `cleanConnection` |
| `Sharing/ShareTriggers.swift`, `Sharing/ShareCompose.swift` | `utils/shareTriggers.js`, `utils/shareCompose.js` | `TRIGGERS`, `triggersFor`, `triggerFor`, `clampEvery`, `shareUnitWords`, `everyText`, `autoShareWords` |
| `Social/Engagement.swift` | `utils/engagement.js` | `ENGAGEMENT_OPTIONS`, `engagementOptions(default)`, `effectiveEngagement`, `engagementToSave`, `engagementLabel` |
| `Spaces/SpacesView.swift`, `Moderation/Moderation.swift` | `utils/spacesView.js`, `utils/moderation.js` | `remoteSpaceWhy` (now with `signedout`), `personWords` |
| `Export/ExportData.swift` | `utils/exportData.js` | `trackerCsv(tracker, entries, ctx)` (a project writes its steps; at `ddecb23` the context carries `partsState`, so a form's private columns are joined in, §10.10) as `Data` + `{slug(name)}.csv` (`text/csv;charset=utf-8`); the JSON file has **no** pure builder on the web (it is built inline in `exportTrackerJson`): `{ exportedAt: ISO now, tracker: { uri, value }, entries: [{ rkey, value }] }`, pretty-printed (2-space), `{slug(name)}.json`, `application/json`; port it as `trackerJson(tracker, entries, now:)` (05 already names it) taking `now` instead of `new Date()` |
| `Emoji/EmojiSearch.swift` | `utils/emojiSearch.js` | `suggestEmojis(name, limit)` |
| `Trackers/SettingsWords.swift` (12, `Util/Trackers/SettingsWords.swift`, proposed at `ddecb23`) | module-private helpers of `TrackerSettings.jsx` (`listWords`, `removalWords`, `stopsWords`), `MoreSection.jsx` (`joinNames`, `ROUTES`, `privateExportNote`), `create/Preview.jsx` (`detailWords`), `WorkoutEditor.jsx` (`unitsByKey`, `unitChoice`), `DetailsFields.jsx` (`nameExample`, `SportField`'s options) | `removalWords(removed)` (`Weight and the Volume total`), `stopsWords(removed)` (` This week’s volume and Heaviest stop counting.`, `""` for none), `privateExportNote(hold, names, files, lead)` (§10.10's two shapes; nil without a hold or names), `detailWords(lines, more)` (§11.6), `unitsByKey(draft)` (each workout column's unit as its owner reads it, none for moving time), `unitChoice(row, sport, current, system)` (`{ value, options, pick }`: the sport's metric and imperial unit, a pin outside them first; picking the system's own unit is no pin), `nameExample(draft)` (a source's name, then at `7ad3c23` a library's `Books` / `Films`, then a sport's, then `namePlaceholder`; §10.4) and `sportOptions(stored)` (`Choose one` disabled when none, an unknown id capitalised first, then the six); suite `SettingsWordsTests` with §10's vectors |
| Phase 8, in other files (this file only calls them) | 07: `units.js` (`DIMENSIONS`, `unitsForDimension`, `recogniseUnit`, `decimalsFor`, `formatNumberIn`), `figures.js` (`isMeasured`, `figureDecimals`, `figureUnit`, `displayToRecord`, `storedToDisplayNumber`), `figureHelpers.js`, `trackerMetrics.js` (`metricsOf`, `isBrokenMetric`, `AGGREGATION_OPTIONS`, `PERIOD_OPTIONS`, `MAX_METRICS`, `metricOptions`, `metricOptionId`, `metricCategories`, `metricProblem`, `suggestedLabel`), `metricForm.js` (`metricsSectionOffered`, `addMetric`, `moveMetric`, `removeMetric`, `restoreMetric`, `labelFollows`, `editMetric`, `targetOf`, `setMetricTarget`, `startTarget`, `metricProblemWords`, `metricRowMeta`, `metricPrivacyLine`, `metricsOnInputSwitch`, `METRIC_LABEL_MAX`; §10.6.1); 08: `fieldPrivacy.js#ownFieldVisibility`, `areas.js#areasWith` and `#canJoinArea` (§10.4, §10.11, §11.7); `fieldPrivacy.js` (`metricReadsPrivate`, `metricShownToOthers`, `viewerRows`, `privatePartsHold`, `routeHold`, `privateInputLocks`, `PRIVATE_LOCK_WORDS`), `rowLocks.js` (`lockedOnce`), `areas.js` (`AREA_WORDS`, `areaPath`, `isAreaFolder`, `areaFolders`, `areaMembers`, `joinedOrder`, `areaCandidates`, `areaReading`, `areaPrivateWords`, `privateMembersLine`, `templateDraft`), `constants/areaTemplates.js`, `hooks/usePrivateInputLocks.js`; 09: `workout.js` (`isWorkout`, `sportOf`, `countWords`; in Swift over one `WorkoutSubject`, the sport resolved once to a `Workout.Sport` with `Workout.sportEntry(of:)`, an unknown or absent one `Workout.fallback`, and every words, metrics and goal function taking that `Sport`, never a string: C-183), `route.js` (`decodePolyline`, `projectRoute`, `IMPORT_ACCEPT`: `WorkoutRoute.decodePolyline`, `.projectRoute(polyline:…)`, `.importAccept`), `routeParse.js` (`fileProblemLine`), `workoutImport.js`, `services/routeFiles.js` (`WorkoutFileReader.read`), `hooks/useWorkoutImport.js` (`WorkoutImportState` and the app's `WorkoutImportViewModel`, C-186) | the rules the area page, the tiles, the routes and the import sheet draw |
| shared, already in other files | `utils/goals.js`, `metrics.js`, `analytics.js`, `readings.js` (`fmtReal`, `fmtShort`, `figureFor`, `weekNumberFigures`), `kept.js` (`paceFor`), `dates.js`, `duration.js` (`formatDurationPadded`, `formatElapsed`), `format.js`, `scale.js`, `labels.js`, `trackerGlyph.js`, `constants/kinds.js`, `constants/gamePresets.js`, `constants/onboardingPresets.js`, `constants/spaces.js` | the engines the models above call |

State machines that are pure enough for TrackerKit (value types with
reducers; the app-target view models only bind them to the store):

- `TrackersViewState` (view, group, query, boardKey, weekOffset, selection;
  selection dropped when the selected tracker leaves the shown groups).
- `FolderSheetDraft` (name, chosen order, moves with the announcement words,
  `blocker`, the members to save). **Obsolete at web `ddecb23`**: the folder
  sheet is gone (§3); replaced by the two below.
- `NewAreaDraft` (§3.2; port of `NewArea.jsx`'s state): `step`
  (`.from`, `.area`), `from` (`.empty` or a template id), `seeded` (the
  choice the name and checklist were made from), `name`, the checklist rows
  (`templateDraft`'s, with `checked`), `tried`; `blocker` (`Give the area a
  name` when the cleaned name is empty), `goOn()` (re-seeds the name and
  rows unless the same choice, and says where focus goes: `.name` for Start
  empty, `.back` for a template on a touch device, which iOS always is),
  `back()` (focus `.choice`), `tick(presetId, on)`, `cleanName` (trim,
  clamp to 100 graphemes and 200 bytes, trim), and the make plan
  (`.seed(name, draft)` or `.create(name)`); the view model performs it and
  opens the area.
- `AreaEdit` (§3.4 to §3.6; the pure half of `useArea`): the order an edit
  starts from (`areaMembersOf(folder).order`, or `joinedOrder(folder,
  part)` before a whole load), `drawnOf(model, items)` (a challenge with no
  row is not drawn), `add(order, uris)` (appended once each, in the order
  given; nil when nothing new), `remove(order, uri)` (with the index, and
  the Undo re-insertion clamped to the order's end, skipped when it is back
  already), `move(order, drawn, uri, ±1)` (among the drawn only, 05's
  `folders.moveMember`, ported as `FolderMembers.moveMember(_:from:to:isShown:)`;
  `(index, count)` for `{name} moved to {i} of {n}.`), the
  names (`nameOf` for rows, `memberName` for the toast: `The challenge`,
  `It`), `cleanDetails`, the delete count (drawn non-challenges plus the set
  aside), the delete sheet's words, and the focus after a remove (next
  row's Remove, else the previous, else Add).
- `ChartDraft` (the chart sheet: draft, refusal, `changed` vs the saved
  widget, the fields to save).
- `TrackerSettingsDraft` (port of `useTrackerSettings` minus the writes:
  initial, draft, goal baseline with the normalise-once rule, share, check-in
  and area picks (the stored ones read with the parts, `areasWith`), new
  area name, `spaceKind`, `partWritable`, `metrics` and `setMetrics` (a
  list or a function of it), the form's `privacy` (`{ visibility: the
  draft's, inSpace, privateOffered }`), `storedVisibility` (a form's stored
  columns' own visibility by key), `storedFields`, `storedRoutes`
  (`public`, `private`, nil) and `routedCount`, `changes`, `dirty`,
  `blocker`, `removed` (`{ columns, totals, metrics }`),
  `adoptConnection(connection, fields)` (drops the measure; takes
  `fields.goal`, bumping `goalKey` and the baseline, and `fields.metrics`),
  `clearConnection`, `goalKey`, and the
  follow-the-store rule of §10.11 (`loadedFrom`, `keepRowIds`, a clean
  draft only); `save` becomes a list of store operations the view model
  performs in order, led by `.readyPrivateSpace` when a column or the
  routes become private (§10.11).
- `CreateTrackerState` (port of `useCreateTracker` + `useTrackerDraft` minus
  the writes: draft (with the sport, §11.3), step, `reachableStep`,
  visibility choice with the account default, space choice, the form's
  `privacy`, check-in and area picks, `spaceKind`, `partWritable` (the
  personal space Create will make counts, §11.5), `followingColumns`,
  `checkinsBlocked`, `seedGoal` once, the create plan: `.readyPrivateSpace`
  first for a form with a private column and no personal space, the
  areas only when `canJoinArea`, §11.7).
- `GoalFormState` (`Util/Goals/GoalFormState.swift`, owner 12, 00 §4.1;
  port of `useGoalForm`: re-init on signature (a
  measured goal's unit too), first emit is a normalisation, every edit
  emits a complete goal, a measured figure left as read keeps its stored
  value; at `7ad3c23` also the plan's state and helpers, §10.6 "The
  plan": `start()`, the Counts, By when, checkpoint edit, Add and Remove
  patches (each date or checkpoint stamping `startDate`), Remove's Undo
  position and its cap of 12, the one-shot `addCheckpoint` consumed once,
  and the pure helpers ported from the JSX's module-private ones:
  `timeHours` (`TIME_HOURS`), `planLook`
  → `(look, figure)`, `currentFigure(goal, shape, ctx,
  entries)` and `checkpointNameExample(value, from:, target:, used:)`;
  and the Goal section's stepper helpers, which `GoalFields.jsx` exports
  or keeps private and no util has (04 §2.9 leaves them to this file,
  C-204's rule; 04's `GoalFormModel` holds none and they read its
  `GoalContext` and `JSFormat.formatNum`): `fmt(_:)` (a stepper's figure,
  up to three places, grouped: `1,250`, `5.25`), `nudges(step:unit:)`
  (`{1 km} less` / `… more`, the unit singular for one),
  `measuredStepper(_ ctx:)` (a measured context's step, places and
  `formatNumberIn(v, unit, trim: true)`; nil when not measured), the
  three also read by the Metrics editor (§10.6.1); `startGoal(_:_:)` and
  `startOn` (a kind's or a column's starting figures, a workout's weekly
  distance and moving-time starts), `readsAs` (a rebinding to a column
  read another way starts over) and `movingHours` (`MOVING_HOURS` 999);
  §10.6's vectors in `GoalFormStateTests`). It reads 04's model through
  one `GoalFormModel(cal:locale:viewer:)` (04 §3.5), which the view model
  builds from `storeClock`'s `cal` and `locale` and `store.unitsViewer`
  (00 §3.8, C-122; the owner's units, as the Metrics editor's, §10.6.1):
  the model's instance methods (`context`, `formFrom`, `goalFrom`,
  `builds`, `canCountFrom`, `startDay`, `checkpointIssues`, …) are
  called on it; `goalKinds`, `reachAggs`, `defaultAgg`, `bindingId`,
  `nextCheckpoint`, `signature`, `targetSpan` and `durationWords` are
  statics on the type, as are its constants (`perDay`, `kindWords`,
  `options`, `checkpointNameMax`).
- `ConnectionEditorState` (port of `useConnectionEditor` minus the writes:
  begin, cancel, draft, offer, locked, shapes, unit/scale (a measured
  amount from scale 0), kept days,
  `scaleFixed`, `saveScale`, `changed`, `dirty`, `blocker`, import choice,
  the save toast words, and the measured amount's connect patch of §10.9:
  `dimension` and `unitOverride` cleared, the goal (its checkpoints too,
  `GoalPace.mapGoalFigures`), value metric targets, quick picks and entry
  bounds re-written; at `7ad3c23` a free amount's at another scale, the
  goal through `rescaleGoal` and the value metrics' targets; either way
  `fields.goal` and `fields.metrics` for the page).
- `ConnectionFormState` (port of `useConnectionForm`'s state: repo status,
  sample per collection, preview keyed by the ready connection with a
  450 ms debounce and stale-answer dropping; the reads injected).
- `ProjectStepsEditor` (the draft step edits with Undo positions) and
  `CategoryListEditor` (rows with stable ids, issues, Undo).
- The Metrics editor needs no state machine of its own: its list edits are
  07's `metricForm` (`addMetric`, `moveMetric`, `removeMetric` with
  `restoreMetric`, `editMetric`, the targets); the view model holds only
  which rows are open (by a key unique per row: a metric's key, `#{i}`
  when it has none, `{key}#{i}` for a repeat) and the announcement.
- `GameMatchState` (busy serialisation, the one held discard Undo per
  tracker, the end toast words) and `CricketTurn`.
- `PhotoViewerState` (index, step, the announcement words).

### 13.1 Screen-file constants and helpers (exported by the scoped JSX, not by `utils/`)

Port these with the view models (or into TrackerKit where noted); each was
read from the source:

| Name (web file) | Value / behaviour |
|---|---|
| `NAME_MAX`, `PROMPT_MAX`, `DESCRIPTION_MAX` (`settings/DetailsFields.jsx`) | 100, 120, 1000 (the Name, `What the check-in asks` and Description fields) |
| `MAX_PICKS` (`settings/PicksEditor.jsx`) | 12 quick picks; a typed pick is rounded to the tracker's precision before the duplicate check |
| `SHARE_MESSAGE_MAX` (`settings/SharingSection.jsx`) | 200 (the auto-share Message) |
| `MAX_FIELDS`, `MAX_ROLLUPS` (`settings/FieldsEditor.jsx`, module-private) | 32 columns, 16 totals |
| `blankColumn()` (`settings/FieldsEditor.jsx`) | `{ id: TID, key: "", label: "", type: "number", unit: "", scale: 0, rating: { min: 1, max: 5, labels: [] }, vocabulary: [], required: false }` |
| `MAX_STEPS` (re-exported by `settings/StepsEditor.jsx` from `utils/projectSteps.js`) | 100 steps; titles 200 graphemes / 400 UTF-8 bytes |
| Folder name (`trackers/FolderTools.jsx`, module-private `MAX_NAME`) | **gone at `ddecb23`** (the folder sheet was removed); every area name is now 100 graphemes / 200 bytes (below) |
| `NAME_MAX`, `NAME_BYTES`, `cleanName` (`trackers/NewArea.jsx`, module-private) | 100, 200; trim, `clampText(_, 100, 200)`, trim (§3.2) |
| `AREA_NAME_MAX`, `AREA_NAME_BYTES`, `AREA_DESCRIPTION_MAX`, `AREA_DESCRIPTION_BYTES`, `cleanDetails` (`hooks/useArea.js`) | 100, 200, 1000, 2000; both trimmed and clamped (§3.6) |
| `UNDO_TTL` (`hooks/useArea.js`, module-private) | 6000 ms: the Remove and Delete toasts' ttl (6 s) |
| `GONE_TITLE`, `GONE_LINE`, `UNRESOLVED` (`area/Area.jsx`, module-private) | §3.3's words: `This area didn’t load` / `This area isn’t on this device yet` / `This area is gone`; `It needs a connection to load. It will open once you are back online.`, `It may have been deleted, here or on another device.`; unresolved `No account has that handle` + `The link may be mistyped, or the handle may have changed.`, `This area needs a connection` + `It opens once you’re back online.`, `This area didn’t load` |
| `HOLD_WORDS`, `PENDING_HEIGHT`, `keepUnit` (`tracker/MetricTiles.jsx`, module-private) | `failed`/`partial` `These figures didn’t load.`, `offline` `These figures load once you’re back online.`; pending block heights `xl` 36, `lg` 32, `md` 28, `sm` 24 (width 88; 56×14 in a row); the note's last space becomes U+00A0 (§7.11) |
| `keepParts` (`tracker/History.jsx`, module-private) | a workout line's spaces inside each ` · `-separated part become U+00A0 (§7.5): `10.2 km · 52:10 · 5:07 /km` → `10.2\u{a0}km · 52:10 · 5:07\u{a0}/km` |
| `ROUTE_HEIGHT` (`tracker/TrackerBody.jsx`, module-private) | 180: the route head's placeholder height, `RouteLine`'s `.lg` height (§7.12) |
| `BOXES` (`shared/RouteFigure.jsx`, module-private) | `sm` 64×48 pad 5, `md` 160×100 pad 7, `lg` 320×180 pad 10 (§7.12) |
| `MAX_PAGES` (`hooks/useRemoteEntries.js`, module-private) | 100 pages of 100 records; past it the read is `partial` (§9.1) |
| `KIND_WORDS` (`tracker/RemoteTracker.jsx`, module-private) | `What it tracks` for a non-number: `a timer`, `notes`, `rows of fields`, `games and matches`, `steps` (capitalised when drawn); a workout its sport's plural (§9.3); a number tracker reads its input's words through 04's `INPUT_WORDS` (`goalText.js`), so a Books or Films tracker (`value`) reads `An amount` (§9.3, §12.4) |
| `SECTION_IDS`, `SECTION_TITLES` (`settings/Sections.jsx`) | `details input goal metrics checkins sharing connection more` → `Details`, `How you log it` (`Steps` for a project), `Goal`, `Metrics`, `Check-ins`, `Sharing`, `From another app`, `More`; the Goal and Metrics sections' meta is `Optional` (`metrics` new at `ddecb23`) |
| `MEASURE_OPTIONS`, `MEASURE_FIXED_NOTE`, `measureOfferWords`, `unitOptions` (`settings/FieldsEditor.jsx`) | `Something else` (`""`) then `Distance`, `Weight`, `Volume`, `Length`, `Elevation`, `Temperature`, `Speed` (07 `DIMENSION_ORDER`); `fixed once you log`; `Measure as {label lower-cased}`; a dimension's units each its own word (§10.5) |
| `DURATION_UNITS`, `DEFAULT_DURATION_UNIT` (`settings/FieldsEditor.jsx`) | `min`, `h`, `s`; `min` (a form's new duration column; a stored unit outside them listed first, `None` when empty; §10.5.3) |
| `AREA_NAME_PUBLIC_NOTE` (`settings/WhoFields.jsx`) | `An area’s name is in the public record. Which areas this tracker is in stays in your private space.` (§10.4) |
| `PRIVATE_SPACE_OFFLINE`, `PRIVATE_SPACE_UNAVAILABLE`, `readyPrivateSpace(newlyPrivate, online:)` (`hooks/useTrackerSettings.js`, exported; New tracker imports them) | `You're offline. A private space is made the first time you use one, so try again when you're back.`; `Private spaces aren’t available here, so no column can be made private.` (both error toasts); true when not needed or the space exists, false after a toast, else the result of `ensurePersonalSpace()` (§10.11, §11.7) |
| `fmt`, `nudges`, `measuredStepper` (`settings/GoalFields.jsx`, exported at `ddecb23` for Metrics), `MOVING_HOURS` (module-private) | a stepper's figure at up to three places, grouped (`1,250`, `5.25`); `{step unit} less` / `… more` (singular for one); a measured context's `{ step, decimals, format: formatNumberIn(v, unit, trim: true) }`, nil when not measured; 999 (a moving time's hours, and 59,940 minutes for its range; §10.6); all into `GoalFormState` (§13), with `startGoal`, `startOn` and `readsAs`, never 04's `GoalForm` (04 §2.9) |
| `TIME_HOURS`, `MEAN_PERIODS`, `planLook`, `currentFigure` (`settings/GoalFields.jsx`, module-private; P9.2) | a time tracker's Hours stepper's most: day 24, week 168, month 744, in all 9,999 (a reach by its Over, unset in all; an average 168; a limit by its Each, unset 168); Averaged over `each week`, `each month`, `in all`; the checkpoint stepper and its figure; where the goal stands for Add (§10.6, "The plan"); all into `GoalFormState` (§13) |
| `COUNTS`, `nameExample` (`settings/GoalPlanFields.jsx`, module-private; P9.2, P9.3) | `Everything` (`all`), `From a date` (`start`) (the web's has `This year`, `year`, between them since 2027-01-01; not carried, 00's I-151); a checkpoint's example name, `The last stretch` / `Three quarters` / `Halfway` by how far along it is (§10.6, "The plan"); into `GoalFormState` |
| `TARGET_ITEMS`, `MAX_HOURS`, `IMPLIED` (`settings/MetricsEditor.jsx`, module-private) | `No target` (`none`), `At least` (`increase`), `At most` (`decrease`); a duration target's hours cap: day 24, week 168, else 9999; the bases with no How: `count`, `ratio` (§10.6.1) |
| `ROUTES` (`settings/MoreSection.jsx`, module-private) | `its routes`, the name the export notes give a workout's private routes (§10.10) |
| `SPACE_ONLY_YOU` (`settings/WhoFields.jsx`) | `Only you. It can't be moved out later.` (the space card's words when your own space is the only one) |
| `ENGAGEMENT_SPACE_REASON` (`settings/WhoFields.jsx`) | `A tracker in a space can't be liked or replied to.` |
| `NEW_AUTO_TRACKER_PATH` (`settings/ConnectionSection.jsx`) | `/trackers/new?kind=auto` → `FlowRoute.newTracker(step: .kind, kind: .auto)` |
| `isMine(uri, did)` (`tracker/Tracker.jsx`) | `splitAtUri(uri)?.did == did` (both non-nil): your repo, so a missing tracker is "gone", not someone else's |
| `useTrackerName(uri)` (`tracker/useTrackerName.js`) | the store tracker's name, else `Tracker` (the settings page's back label) |
| `focusTimeFoot()` / `focusGameFoot(delay)` (`time/TimeParts.jsx`, `game/GameFoot.jsx`) | after Discard / an end: focus the foot's primary (`Start` / `Start a match`), else the screen; `focusGameFoot` waits 320 ms after a sheet (`AFTER_SHEET_MS`) |
| `editEntry(tracker, entry)` (`tracker/History.jsx`) | see §7.5 |
| `useBoardControls({ phone, board })` (`boards/BoardControls.jsx`) | the board picker, `New board`, the board's `⋯` and their sheets (§5.2): `BoardControlsModel` in the app target |
| `holdUndo(id)` / `dropUndo()` (`boards/undoToast.js`) | one held chart Undo toast at a time; holding a new one dismisses the old; any sheet over the board drops it (`BoardUndo`) |
| `ARMED_MS` (`trackers/ViewSwitch.jsx`) | 5000 ms focus hand-off across the web's List/Board remount; **not ported** (one native screen, §1.3) |
| `PREVIEW_DELAY` (`hooks/useConnectionForm.js`), `SHORT_LIST` (`settings/ConnectionFields.jsx`) | 450 ms preview debounce; 6 source choices before `Show all {n}` and the search field |
| `segmentsFit` first paint (`hooks/useTimeCategoryFit.js`) | before the row is measured (or with no measurer) the answer is `labels.count <= 3`; measured with the display font at 700, 16 pt phone / 15 pt iPad |
| `cardStart` (`hooks/useTrackerSettingsPreview.js`, module-private) | the settings preview card's opening figure: a count, today's value at the tracker's precision (`0` when none); an amount, `CheckinFlow.amountStart(t, entries, today)` at its precision (a measured amount: already a display number, at 07 `figures.figureDecimals(t)` places); nil for every other kind |
| `FAILED_LINE` (`shared/MissingRecord.jsx`) | `The server didn’t answer. Check the connection and try again.` (a `.failed` card's message when the caller gives none) |
| `TryAgainButton` (`shared/MissingRecord.jsx`) | label `Try again`, busy `Loading again`; §1.5 |
| `useRefusedCard(uri, active)`, `madeState(toast)`, `LOADED_AT` (`shared/MissingRecord.jsx`) | `.refusedCard(uri:active:)` and the made-toast route hint (§1.2, §1.5); `LOADED_AT` (only a toast id from this page load) is web mechanism, replaced by a one-shot hint |
| `loadNotice` (`shared/LoadNotice.jsx`) | TrackerKit `LoadNotice.make` (§1.5) |
| `GONE_TITLE`, `GONE_LINE`, `UNRESOLVED` (`tracker/Tracker.jsx`, module-private) | the §7.1 words: titles `This tracker didn’t load` / `This tracker isn’t on this device yet` / `This tracker is gone` / `This tracker wasn’t saved`; lines (offline) `It needs a connection to load. It will open once you are back online.`, (gone) `It may have been deleted, here or on another device.`, (refused) `The server refused it, so it isn’t in your account. Make it again.`; unresolved `No account has that handle` + `The link may be mistyped, or the handle may have changed.`, `This tracker needs a connection` + `It opens once you’re back online.`, `This tracker didn’t load` |
| `BoardPending` (`trackers/Board.jsx`, module-private) | §4.5's linked board states |
| `TrackerSkeleton` (`tracker/TrackerSkeleton.jsx`) | §7.10 |
| `focusRowAt(rows, index)` (`tracker/focusRow.js`) | after Show older (History, Journal): focus the first new row's first button, else the row (made focusable); read after the next frame |
| `TRACK_TOO_WAITS` (`friends/trackToo.js`, 13's) | §9.3's held words: `wait` `Your trackers are still loading.`, `failed` `Couldn’t load your trackers, so whether you track this already isn’t known.`, `offline` `Your trackers load when you’re back online, and then you can track this too.` |

---

## Verification log

Adversarial pass over this file against `src/screens/{trackers,tracker,create,boards}/**`,
`src/ui/charts/*`, the hooks they use (`useTrackerClock`, `useArmedClock`,
`useMinute`, `useOneTap`, `useTrackerGroups`, `useDashboardBoard`,
`useTrackerSettings`, `useTrackerSettingsPreview`, `useCreateTracker`,
`useTrackerDraft`, `useProjectSteps`, `useGameMatch`, `useCricketTurn`,
`useJournalPhotos`, `useConnectionEditor`, `useConnectionForm`,
`useTimeCategoryFit`, `useRemoteRecord`, `useSpaceRecord`, `useWakeLock`)
and the utils they call (`boardGroups`, `boardTiles`, `oneTap`,
`trackerPage`, `trackerPageLog`, `entryActions`, `dashboard`, `charts`,
`timeTracking`, `clock`, `journal`, `projectSteps`, `game`,
`gameScorecard`, `trackerForm`, `trackerDraft`, `trackerSettings`,
`goalForm`, `shareTriggers`, `shareCompose`, `engagement`, `spacesView`,
`exportData`, `dates`), plus `app/routes.jsx`, `app/nav.js`,
`app/RecordRoute.jsx`, `state/trackerStore.js` (dashboard/widget actions,
leak refusals) and `src/ui/tokens.css`.

**Checked (about 300 claims):**

- Constants, enums and limits: 38 (every field `maxLength`, picks 12,
  columns 32, totals 16, steps 100 and 200/400 B, categories 64 and 40/80 B,
  rating labels 16, board/chart names 200, charts 100, journal page 25,
  preview debounce 450 ms, six source choices, inspector 340 pt,
  `tracker-last-clock`, `RANGES`, `PERIODS`, `AGGREGATIONS`, `STATS`,
  `chartKinds`, `GOAL_KIND_WORDS`, `TRIGGERS`, `KINDS`, `AUTO_KIND`,
  `STEPS`, `NUMBER_INPUTS`/`NOTE_STYLES`, `resultModes`, the game template
  list (printed with node), `ENGAGEMENT_OPTIONS`, `VISIBILITY`, `CHARTABLE`).
- Algorithms and models: 41 (`checkinGroups` ordering and claiming,
  `folderGroups` with/without empty folders, `filterGroups`/`matchesQuery`,
  `countTrackers`, `folderMembersToSave`, `rowReading` (every row of the
  table), `tileModel` mapping and `BoardTile` sizing/`valueSize`/height
  rules, `oneTapFor`, `heroModel` (every row), `monthModel`/`monthMeta`,
  `weekStats`, `historyItems` day words, `mainAction`, `presetWrite`,
  `askedIn`, `goalRowWords`, `widgetTile` notes/alt/kind words,
  `phoneSpans`, `placeChart`, `lineGoalTop`/`barGoalTop`,
  `heatmapColumns`, `ratePeriod`/`statOptions`, `defaultDraft`,
  `segmentsFit`, `startCategory`, `categoryChoices`, `conflictChoice`,
  `defaultGoal`/`startGoal`, `searchIdeas`, `reachableStep`/`stepValue`,
  `copyName`, `mergeMilestones`, `linkedTitle`, `entryName`,
  `deleteEntryWords`, `endButton`, `recordRows`).
- Test vectors re-run with node against the real JS (scratch script
  outside the repo): 24, all matching the spec after the corrections below
  (e.g. Run 14.1 of 20 km: row `14.1 of 20 km this week`, tile note `5.9 km
  to go`, hero note `5.9 km to go this week.`; a monthly sum reads `… this
  month`; `phoneSpans([w,f,w,f,f,f]) = [2,2,2,1,1,2]`; `lineGoalTop(5,0,10)
  = 50`, `barGoalTop(5,20) = 75`; `segmentsFit(360,[80,80,80]) = true`;
  `precisionOptions(3)` adds `5.250`; `checkinWhen` random → `Twice between
  10:00 and 20:00`; `linkedTitle` → `Run 20 km a week`; `copyName("")` →
  `Tracker copy`; the toggle limit default is 0). Three of the helpers
  (`clampText`, `phoneSpans`, `segmentsFit`) were also compiled and run as
  Swift 6 with `/usr/local/bin/swift -swift-version 6` on Linux and gave
  the same outputs, as did a `@MainActor protocol` for the injected delete
  actions.
- Verbatim user-visible strings: about 150 (list/board/states, folder and
  board sheets, chart sheet refusals and labels, page Gone/Waiting, foot
  labels and toasts, history and journal menus/toasts, reconcile card,
  running clock and Discard, project steps, game sheets and toasts,
  someone else's tracker and every `remoteSpaceWhy` line, settings
  sections, blockers and leave sheets, connection section toasts, More,
  New tracker titles, buttons, leave sheet and create toasts, preview
  placeholders).
- Layout values against CSS/tokens: 34.
- Store actions, side effects and error paths: 26 (`createDashboard`,
  `createWidget`/`updateWidget` refusals, `deleteDashboard`,
  `deleteWidget`, `reorderWidgets`, folder writes and toasts,
  `deleteEntry` toasts, `restoreEntry`, clock start/stop toasts,
  `resolveTimerConflict`, `cancelClock`/`restoreClock`, game
  start/end/discard/round Undo, `useProjectSteps.remove` Undo,
  `useTrackerSettings.save` ordering, connection save toasts, create's
  space and offline-import paths, Duplicate/Delete/Archive).
- Navigation and routes: 12 (`routes.jsx` redirects, `RecordRoute`
  suffixes, `trackerSettingsPath`, the movers, `/trackers/new` steps,
  `?kind=auto`, `?in=personal`, `?board=`, `?group=folder`).

**Corrections made (old → new):**

1. §2.3 iPad list card radius `26` → `24` (`--r-card`).
2. §2.5 `TrackerRow(color: labelOf(tracker)…)` → `colorIdOf(tracker)`
   (`labelOf ?? "grey"`); added the two name fallbacks (`Untitled` in the
   row, `this tracker` in `oneTapFor`'s labels).
3. §2.5 reach-goal reading tail ` this week` (for every sum/mean) →
   ` {scopeWords(goalScopeOf(goal))}`: `today` / `this week` / `this
   month` (verified: a monthly sum reads `14.1 of 200 km this month`).
4. §3.2 folder order row name `15 at 700` → `16/22 at 700` (min 52 pt).
5. §4.2 board group title `display 18–20 at 800` → `display 19/24 at 800`
   (`--fs-section`).
6. §4.4 Command-click mapping `.onTapGesture` with
   `EventModifiers.command` (no such overload) →
   `.simultaneousGesture(TapGesture().modifiers(.command)…)`; the web's
   check is meta, ctrl, shift or a non-primary button, not only Command.
7. §5.1 widget refusal toast `can't` (straight) → `can’t` (curly), tone
   `error`; `updateWidget` refuses the same way (was: only `createWidget`).
8. §5.4 range words: added `the last 90 days` and the `RANGE_WORD` rule.
9. §5.5 Arrange heading `15 at 800` → `16/22 at 800`.
10. §5.6 "`createWidget` returning nil keeps the sheet open" →
    `createWidget` **or** `updateWidget`; added how the sheet seeds its
    draft.
11. §6 `DayBoxes` alt `{done} of {n}` → `{n}` = days minus future; the
    noun rule.
12. §7.4 preset quick pick "the first preset" → the first preset that has
    a value (also for the legacy `timer` input).
13. §7.7 photo thumbnail radius `14` → `12` (`--r-segment`); alt text
    `12 at 600` → `12/16 regular`.
14. §8.1 running card radius `26` → `24`; its line `14/20 at 600` → `14/20
    at 700`; the pulse is to 0.35 opacity.
15. §8.2 `TabView(.page(indexDisplayMode: .never))` (not an initialiser) →
    `.tabViewStyle(.page(indexDisplayMode: .never))`.
16. §9.1 `PublicRecordService.getRecordFromPds` →
    `IdentityResolver.getRecordFromPds(_:collection:rkey:)` (03);
    `SpaceService.readMemberRecord(uri)` (does not exist) →
    `SpaceService.readAcrossMembers(space:collections:dids:)` + match by
    did/rkey/collection; added the `error` reason and the keep-what-was-read
    rule.
17. §10.3 settings sections `28 pt apart` → `32 pt` (`--s-8`), max 640 pt.
18. §10.5 `DatePicker(.compact)` → `DatePicker(…).datePickerStyle(.compact)`
    with an optional binding.
19. §10.5.1 category note: the New-tracker sentence also shows in settings
    until the stored tracker has categories and entries; the Remove toast
    only for a non-blank row; the 60-character field and Save's cleaning.
20. §10.5.3 Totals: `+ Add a total while under 16` → only with at least one
    number column and under 16; iPad column card is `surface` + `line`
    ring.
21. §10.5.5 the score select "two or more number columns" → two or more
    number, rating or duration columns; `Who wins` only with one; the
    scored column loses Remove once locked.
22. §10.6 default goals: "0 for a yes/no to stop" → 0 a day for **any**
    yes/no limit; added the yes/no reach (5 a week), game reach (count 10),
    rating (no reach/range/limit default) and a form's binding.
23. §11.6 preview card radius `24` → `28` (padding 18/20); amount `0.0` →
    zero at the tracker's precision (`0`, `0.0`, …), for the card and the
    tile.
24. §11.3 `searchIdeas` match fields and tie-break completed (description,
    vocabulary; accents folded; shorter name, then alphabetical).
25. §13 Export row: `trackerJson` does not exist on the web (the JSON is
    built inline in `exportTrackerJson`); documented its exact shape,
    filename and mime.
26. §13 Connections row: `knownSource`, `usualDateField`, `looksLikeNsid`
    come from `connection.js`; `autoUnitHint` and `CONNECTION_HONESTY` from
    the screen file `ConnectionFields.jsx`.
27. §13 EntryActions row: the injected store protocol must be
    `@MainActor` for Swift 6 (`TrackerStore` is main-actor isolated); the
    confirm closure `@MainActor`; the exact toasts.

**Added:**

- §4.2 item 5: grouped by folder, the board shows no empty folder, no
  folder `⋯`, no `New folder`.
- §5.1 the store side effects of each dashboard/widget write.
- §5.3 `phoneSpans`' odd-run rule with a verified vector.
- §6 `MiniBars` minimum bar (8 pt) and pending (10 pt) heights.
- §7.5 `editEntry`'s exact call.
- §8.6 what `Days missed` counts.
- §10.5.2 the word clamp and placeholder rule.
- §13.1, every constant and helper the scoped JSX exports that the spec
  had not named (`NAME_MAX`, `PROMPT_MAX`, `DESCRIPTION_MAX`, `MAX_PICKS`,
  `SHARE_MESSAGE_MAX`, `MAX_FIELDS`, `MAX_ROLLUPS`, `blankColumn`,
  `MAX_STEPS`, the folder name limit, `SECTION_IDS`/`SECTION_TITLES`,
  `SPACE_ONLY_YOU`, `ENGAGEMENT_SPACE_REASON`, `NEW_AUTO_TRACKER_PATH`,
  `isMine`, `useTrackerName`, `focusTimeFoot`/`focusGameFoot`,
  `useBoardControls`, `holdUndo`/`dropUndo`, `ARMED_MS`, the connection
  form's delay and list size, `segmentsFit`'s first paint, `cardStart`).

**Cross-spec conflicts (noted, not resolved):**

- `useArmedClock`: this file (§1.4, §12.3 item 7, §13) ports it as
  TrackerKit `ArmedClock` for App Intents; 11-screens-home-checkin (header
  and its log item 27) calls it dead code with no port and removed
  `ArmedClock`. 04-utils-core owns `clock.js` as `Util/Time/ClockMemory.swift`
  (`ClockMemory`, `Clocks`), not this file's `Time/Clock.swift` +
  `LastClockStore`.
- `ClockWords`: 11 uses it for the duration/elapsed formatters; §13 here
  uses `ClockWords.stopped/startedOver` for the clock toast words.
- Toast API: this file writes `ToastCenter.push(message, tone:, ttl:
  seconds, action:)`; 11 writes `push(message, type:, ttl:…)`; 02 writes
  `push(_:_: ToastKind, ttl: Duration?…)`; 10 makes `ToastCenter` app-side
  while 02/11 put it in TrackerKit.
- First run replay: this file's `OnboardingCenter.open()` vs 11's
  `OnboardingStore.open()`.
- The Trackers tab root: this file's `TrackersScreen` vs 11's route table
  `TrackersView`.
- `FlowRoute.newTracker(step:)` (11) vs `.newTracker(step:, kind:,
  startIn:)` here (11 already logs it).
- TrackerKit paths: §13 here uses `Trackers/…`, `Lists/Journal.swift`,
  `Datasets/…`, `Projects/…`, `Games/…`, `Time/…`, `Social/Engagement.swift`,
  `Sharing/ShareTriggers.swift`; 04/05/06 own these modules under `Util/…`
  (`Util/Journal.swift`, `Util/Dataset.swift`, `Util/Project/ProjectSteps.swift`,
  `Util/Games/GameScorecard.swift`, `Util/Time/TimeTracking.swift`,
  `Util/Social/Engagement.swift`, `Util/Social/Share/ShareTriggers.swift`).
- One-tap entry point: here `OneTap.oneTapFor(tracker, entries, running)`;
  05 `OneTap.action(for:entries:running:now:)`; 11 without `now`.
  Settled by 00 §5's rename table: `OneTap.action(for:entries:running:now:cal:)`
  everywhere (§2.5, §13).
- Export: 05 lists `ExportData.trackerJson` and `filename(for:)` as if
  ported; the web has no `trackerJson` (see correction 25).

**Residual concerns:**

- `ConnectionFields.jsx` (716 lines) and `useConnectionForm`/
  `useConnectionEditor` were spot-checked (about 30 strings, the six-choice
  list, the 450 ms debounce, the save toasts), not read line by line; the
  §10.9 preview and past-history sentences beyond those were not each
  re-derived.
- `Scorecard.jsx`'s cricket grid labels, `sideWords` and the
  `cricketTurnWords` outputs were checked by name and shape, not with test
  vectors.
- Primitive-level geometry the screens rely on (the `Tile`, `SolidHero`,
  `ChoiceCard`'s ring and badge, `InspectorPanel`) was taken from file 10
  and not re-verified here.
- `shortDate` and `dayHeading` use the device locale on the web
  (`toLocaleDateString`); the examples (`12 Oct`, `Thursday 15 October`)
  are en-GB. Swift must use `Date.FormatStyle` with the user's locale, so
  test vectors need a fixed locale.
- The web marks several copy strings with straight apostrophes (§12.3 item
  2); this file prints them as the web does. The normalisation decision is
  still the owner's.

## Update log (2026-11-22: web 80b1978 → 71efad6)

Read against `git diff 80b1978 HEAD` of `src/screens/{trackers,tracker,create,boards,shared}`
(34 files), the hooks they use that changed (`useDashboardBoard`,
`useRecordUri`, `useRemoteRecord`, `useSpaceRecord`, `useTrackerSettings`,
and as consumers `useOwnRecords`, `useSignedOut`, `useLoadRetry`,
`useResolvedDid`, `useBlockedBy` in `useChallengeBlocks`,
`useDocumentTitle`), the utils behind them (`trackerPage`, `ownRecords`,
`entryActions`, `oneTap`, `dashboard`, `shareBoard`, `trackerForm`,
`spacesView`, `readings`, `mobileAutofocus`), `state/loadErrorStore.js`,
`state/toastStore.js`, the store's refused-write and no-account parts,
`app/nav.js` (`publicPageOf`, `usePublicBack`, `isPushed`),
`app/gate.js#signedOutView`, `app/pageTransition.js`, the `src/ui`
primitives these screens draw (`Tile`, `TrackerRow`, `StepList`,
`FocusBar`, `Section`, `Sheet`, `SolidHero`), `docs/design/spec.md` §3.5,
§6 "Signed-out public pages", §8 and §10 item 5, and the plan's session
rows for #158 to #164. Vectors were recomputed with Node 22 over the JS at
HEAD (scratch scripts outside the repo, the check scripts' pinned clock and
fixture at 18 Oct 2026 20:20 UTC); `loadNotice` lives in a JSX file, so its
function body was read out of `LoadNotice.jsx` and run as is.

**Changed, by section:**

- Scope table, Read with, Contents: added `TrackerSkeleton.jsx`,
  `focusRow.js`, `screens/shared/LoadNotice.jsx` and `MissingRecord.jsx`
  (`Tracker/Screens/Shared/`, this file's), the consumer hooks, D-22, and
  D-8 as decided.
- Conventions: a control's label starts with its visible words (spec §8,
  WCAG 2.5.3); page titles become navigation titles (the tab title is not
  ported); no field takes focus on open unless a tap made it
  (`mobileAutofocus`); a toast with an action stays at least 8 s and holds
  under focus (`toastStore.ACTION_TTL`, `holdToast`; 02's
  `ToastCenter.actionTTL`, `hold(_:_:)`); the store's create and copy
  actions return `RepoRecord?` (02).
- §1.1: `Shared/LoadNoticeView.swift`, `Shared/MissingRecordView.swift`,
  `Tracker/TrackerSkeleton.swift`, `Tracker/RemoteTrackerViewModel.swift`;
  `TrackerRouteView`'s states; the view model list points at 00 §5's
  canonical names.
- §1.2: a handle that doesn't resolve (11's `RecordUriState`, port of
  `useRecordUriState`); the made toast riding to the new page
  (`madeState`, as a one-shot route hint); which tracker routes are public
  signed out (`publicPageOf`, `signedOutView`).
- §1.5 (new): `LoadNotice` (pure, with vectors), `LoadNoticeView`,
  `MissingRecordView`, `TryAgainButton` (busy `Loading again`, through
  `store.retrying`, focus to the title when replaced), `.refusedCard`
  (`useRefusedCard` over 02's `claimRefused`, called from
  `.onChange(of: store.refused, initial: true)`), and `LoadErrorCenter`
  registration (`useLoadErrorCard`).
- §2.2, §2.7, §2.8: the load line under the switch; the failed-first-load
  card only with nothing at all (`status == .error && total == 0`), new
  words and icons (`Your trackers didn’t load`, `Check the connection and
  try again.` / `They load when you’re back online.`), Try again busy
  through the store's retry; the phone's no-trackers card offers only
  `Show me ideas`; every tracker archived (`Your tracker is archived` /
  `Every tracker is archived`, `Unarchive one to log it again, or make a
  new one.`, Archived open). Source `Trackers.jsx#ListState`.
- §2.5: the toggle's label is now one, `{name} done today`, with the
  pressed state carrying done (`oneTap.js`); a project's or game's `Open`
  is hidden from VoiceOver and the keyboard, as its href is the row's own
  (`ui/TrackerRow.jsx`); two-line name and reading. Vectors recomputed.
- §3.2: the folder name field does not take focus on open on iOS (it has
  no `data-tap-focus`).
- §4.2, §4.4, §4.5, §4.7: the load line on the board; with every tracker
  archived only the board picker (no week, group or New board) and the
  card `Your tracker is archived` / `Every tracker is archived`, `Unarchive
  one to see it here.`, `See it in the list` / `See them in the list`; a
  linked board's pending states (`Loading the board` with tile skeletons,
  `This board isn’t on this device yet`, `This board didn’t load`, `Show
  your trackers`; `Board.jsx#BoardPending`); a tile's link named by the
  tracker (iPad `{name}. Show in the panel`), its figures read once
  (`BoardTile.jsx`); `summary` no longer read.
- §5.1: a linked board falls back only on `missingState == .gone`
  (`useDashboardBoard`'s `pending`); `widgetTile` and the share payloads
  take `now`.
- §5.3: a full board's `Add a chart` holds and toasts `A board holds 100
  charts. Remove one to add another.` (`DashboardView.jsx`).
- §5.4: a chart tile's link `{heading}. Open {name}` only when the heading
  differs (`WidgetTile.jsx`); the calendar's alt drops `, the most 1 … in a
  day` (`dashboard.js`), with vectors.
- §5.6: the archived words when nothing can be charted
  (`archivedChartable`) and a foot with only Cancel; the save error is
  always `That didn’t save. Try again.` (`ChartSheet.jsx`).
- §7.1: rewritten over `missingState` and `RecordUriState`: Skeleton,
  Unresolved (`No account has that handle`, `This tracker needs a
  connection`, `This tracker didn’t load`), Not saved (`This tracker
  wasn’t saved`, New tracker), Gone, Not on this device (now curly), Didn't
  load; the History page's `History, {name}` label and its out-of-date
  line (`Tracker.jsx`).
- §7.2: the panel's `These figures may be out of date.` line.
- §7.3.1: no month meta when nothing was ever logged (`monthModel`), with
  vectors.
- §7.4: `Add past session for {name}`, `Same again: {Thursday}’s session`,
  `Mark done: {name} today` / `Done: {name} today. Undo` and that pick no
  longer a toggle (`TrackerFoot.jsx`, `mainAction`); a project with no
  steps has no foot (the reason `Add steps in settings.` is gone); the
  owner's decision on `Log {name}`. Vectors recomputed.
- §7.5: the entry menu's `{day}, {at}` (`historyItems.at`); focus after
  `Show older entries` (`focusRow.js`); no `0 entries` heading; the photo
  refusal in `deleteEntry` (`entryActions.js`), with vectors.
- §7.8, §7.9: the new states; the foot's pick not a toggle; announcements
  and focus hand-off. §7.10 (new): `TrackerSkeleton`.
- §8.1: `Add past session for {name}`. §8.2: a journal day is a heading,
  not a labelled region; focus after `Show older {notes}`. §8.3: no `No
  steps yet. Add the first one.` (`ProjectSteps.jsx`). §8.4: `Log a past
  one: a match of {name}`; WhoSheet never focuses its field on open on iOS.
- §9.1: `useRemoteRecord`'s `offline` / `failed` / `busy` / `retry` and
  `remoteReadFailure`; `useSpaceRecord`'s `signedout`, `busy`, `retry`;
  the block read first (13's `BlockSet.blockedBy`).
- §9.2: the skeleton while loading or while the block read is out; the
  can't-be-shown table (`RemoteTracker.jsx`), replacing `This tracker
  can't be shown` with its old public and offline lines; `remoteSpaceWhy`
  gains `signedout`.
- §9.3: `Tracking it` once you have a copy; Track this too held by
  `ownRecordsState` and 13's `TrackThisToo.waits`; the toast's full stop;
  the made toast to the copy's page.
- §9.4 (new): signed out (D-22): `PublicTracker`, the eyebrow
  `{person}’s tracker`, what is dropped, `usePublicBack`, the title.
- §10.1: `{title}, {name}` for VoiceOver. §10.2: rewritten (unresolved
  handle, not saved, didn't load, the out-of-date line;
  `TrackerSettings.jsx`). §10.3: the Save bar over the clock strip. §10.5:
  `Logged as` (`InputFields.jsx`); move announcements in `CategoryEditor`
  and `StepsEditor`. §10.9: the three read failures are alert error lines
  (`ConnectionFields.jsx`). §10.10: `Made a copy.` and the made toast.
  §10.11: the draft follows the stored tracker while clean
  (`useTrackerSettings`, `keepRowIds`, `goalKey`).
- §11.2: the iPad Cancel's name and Esc; step motion (spec §3.5, mapped to
  a native transition) and focus to the step's title; focus to the first
  kind and the reason describing the kinds (`NewTracker.jsx`); the reason
  line always mounted. §11.5: `In which space` (`WhoFields.jsx`) and D-8's
  words; the one page's blocker order. §11.6: an empty project's preview
  tile (`previewModel`), with vectors. §11.7: the made toast and a refused
  create. §11.8: the step list's names as `StepList` builds them (this
  file had them wrong before the window, too).
- §12.3: items 1 to 3 updated (the owner's `Log {name}`, the apostrophes
  left, D-8 decided); items 11 to 13 added (D-22, never read a failed load
  as gone, settings sections and motion). §12.4: closed (00 C-64, C-95).
- §13 and §13.1: `missingState`, `remoteReadFailure`, `ownRecordsState`,
  `LoadNotice`, `archivedChartable`, `keepRowIds`, the `deleteEntry`
  refusal, `remoteSpaceWhy`'s `signedout`, the settings draft's follow rule;
  the new screen constants (`FAILED_LINE`, `TryAgainButton`,
  `useRefusedCard`/`madeState`, `GONE_TITLE`/`GONE_LINE`/`UNRESOLVED`,
  `BoardPending`, `TrackerSkeleton`, `focusRowAt`, `TRACK_TOO_WAITS`).

**Not ported (web mechanism), said where the spec touches it:** the tab
title (`useHeadingTitle`, `useDocumentTitle`), the View Transitions API
(step motion is a native transition, §11.2; a settings section stays a
native push, §12.3 item 13), `mobileAutofocus` itself (its rule is kept),
`LOADED_AT` (a one-shot hint instead), the launch update gate and
"Updating the app" in a tracker's hero (#164, the App Store updates the
app), `isPushed` in New tracker (a cover always dismisses).

**Vectors computed (node, HEAD):** `loadNotice` ×9; `missingState` ×10 and
`remoteReadFailure` ×8 (checked against 05's names, not restated);
`ownRecordsState` ×6; `oneTapFor` toggle ×3; `mainAction` ×7;
`historyItems` `at`/`time` ×4 trackers; `monthModel` meta ×3;
`previewModel` project tile ×2; `widgetTile` heatmap alt ×2;
`archivedChartable` ×2; `remoteSpaceWhy('signedout')`; `deleteEntry` with
photos ×3; `keepRowIds` ×1.

**Checked and found unchanged:** `TrackerBody.jsx`, `EntryImages.jsx`,
`time/TimeParts.jsx`, `ReconcileCard.jsx`, `game/GameTop.jsx`,
`MatchSheet.jsx`, `Scorecard.jsx`, `project/LinkStepSheet.jsx`,
`journal/PhotoViewer.jsx`, `DeletePhotosSheet.jsx`, `trackers/FolderTools.jsx`,
`TrackersTop.jsx`, `TrackerListRow.jsx` (its behaviour changed only
through `oneTap.js` and `TrackerRow`), `ViewSwitch.jsx`, `useTrackersView.js`,
`boards/BoardSheets.jsx`, `ArrangeList.jsx`, `ChartPicture.jsx`,
`create/Preview.jsx`, the settings files not named above, `shared/TrackerGlyph.jsx`;
the hooks `useTrackerGroups`, `useOneTap`, `useTrackerClock`, `useArmedClock`,
`useMinute`, `useTrackerDraft`, `useCreateTracker`,
`useTrackerSettingsPreview`, `useTrackerSettingsReveal`, `useGoalForm`,
`useConnectionForm`, `useConnectionEditor`, `useProjectSteps`,
`useGameMatch`, `useCricketTurn`, `useJournalPhotos`, `useImageDrafts`,
`useTimeCategoryFit`, `useStableRowIds`, `useWakeLock`; the utils
`boardTiles`, `boardGroups`, `timeTracking`, `clock`, `journal`,
`projectSteps`, `project`, `pace`, `game`, `gameScorecard`, `cricket`,
`goalForm`, `trackerSettings`, `connectionForm`, `connection`,
`shareTriggers`, `shareCompose`, `exportData`, `emojiSearch`, `analytics`,
`goals`, `metrics`; `src/ui/charts/*`; `heroModel` and the row readings
(`readings.trackerReading`'s change reaches Home only).

**Not verified:** no screen was shot (the harness needs Playwright); the
FolderSheet blur on a touch device is read from `mobileAutofocus.js` and
`Sheet.jsx`'s effect order, not run; the exact iPad tile-skeleton height
comes from `Trackers.module.css` (140 px from 1000 px), not from a render;
the names this file takes from 11 (`RecordUriState`, `usePublicBack`'s
port, `RouteHints`' made toast), 13 (`BlockSet.blockedBy`,
`TrackThisToo.waits`) follow the brief and those specs as they stood
during this update, which were being edited at the same time. 02's
(`refused`, `retrying`, `wasRefused(_:)`/`claimRefused(_:)` over
`String?`, no `useClaimRefused` counterpart, `ToastCenter.actionTTL` /
`hold(_:_:)` / `isShowing(_:)`, the create and copy actions returning
`RepoRecord?`) and 01's `AppInfo` were confirmed by the coordinator once
those specs finished, and are used as such.

## Update log (2026-12-16: web 71efad6 → ddecb23)

Part 1 of 2 (the list, the board, the areas, a tracker's page, the boards,
someone else's tracker, §1 to §9 and the TrackerKit half in §13); part 2
(§10 settings, §11 New tracker) extends the table and the "For 00"
subsection below. Read against `git diff 71efad6 HEAD` of this part's 29
web files: `hooks/useArea.js` and `hooks/useRemoteEntries.js` (new),
`hooks/useTrackerGroups.js`; `screens/area/Area.jsx`, `AreaSheets.jsx`,
`Area.module.css` (new); `screens/trackers/Trackers.jsx` (+ css),
`TrackerListRow.jsx`, `FolderTools.jsx` (−248 lines: the folder sheet and
its menu gone), `NewArea.jsx` (new), `Board.jsx`, `BoardTile.jsx`,
`useTrackersView.js`; `screens/tracker/Tracker.jsx` (+ css),
`TrackerBody.jsx`, `TrackerFoot.jsx`, `History.jsx`, `RemoteTracker.jsx`,
`MetricTiles.jsx` (+ css) and `WorkoutParts.jsx` (new),
`workout/ImportSheet.jsx` (+ css, new); `screens/shared/RouteFigure.jsx`
(new); `screens/boards/BoardControls.jsx`, `WidgetTile.jsx`. New and
heavily changed files were read whole at HEAD, with the utils, hooks and
benches behind them: 05's `trackerPage.js` (`figureSpec`, `metricTiles`,
`metricYields`, `formBests`, `workoutWeek`, `workoutRowWords`,
`workoutBestRows`, `latestRoute`, `privateHistoryNote`), `boardTiles.js`
(`metricLines`, `chart.route`), `boardGroups.js` (`folderGroups` with
parts), `trackerPageLog.js#columnPrivacyNote`, `dashboard.js`
(`widgetReadsPrivate`), `project.js` and `projectSteps.js` (`partsState`);
08's `areas.js`, `fieldPrivacy.js`, `rowLocks.js`, `constants/areaTemplates.js`,
`hooks/usePrivateInputLocks.js`; 09's `workout.js`, `route.js`,
`routeParse.js`, `workoutImport.js`, `services/routeFiles.js`,
`hooks/useWorkoutImport.js`; 07's `figures.js` and `trackerMetrics.js`;
`app/nav.js#openArea`, `AREAS_PATH`, `app/overlays.js#openImportSheet`;
`check-trackers`, `check-areas`, `check-metrics`, `check-private-fields`,
`check-workouts`, `check-routes`, `check-workout-import`; and
`docs/design/spec.md` §6 ("Areas", "Metrics", "Private fields",
"Workouts", "Routes") and §10.29 to §10.31. `TrackerSettings.jsx` and
`settings/*` are part 2's. None of the Phase 8 screens has an artboard;
they are specified from the JSX and spec.md, and §12.3 item 14 says so.

Part 2 of 2 (§10 a tracker's settings, §11 New tracker, their rows in the
header, §1.1, §12 and §13) read `git diff 71efad6 HEAD` of its files:
`screens/tracker/TrackerSettings.jsx`; `settings/Sections.jsx`,
`DetailsFields.jsx`, `InputFields.jsx`, `FieldsEditor.jsx`,
`GoalFields.jsx`, `WhoFields.jsx`, `MoreSection.jsx`, `PicksEditor.jsx`,
`SharingSection.jsx`, `StepsEditor.jsx`, and the new
`MetricsSection.jsx`, `MetricsEditor.jsx` (+ css) and `WorkoutEditor.jsx`
(read whole); `screens/create/NewTracker.jsx`, `Steps.jsx`,
`OnePage.jsx`, `Preview.jsx`, `Create.module.css`; the hooks
`useTrackerSettings.js`, `useTrackerSettingsPreview.js`,
`useCreateTracker.js`, `useTrackerDraft.js`, `useGoalForm.js`,
`useConnectionEditor.js`; with the utils behind them read at HEAD: 05's
`trackerForm.js` (the Phase 8 exports, `removedParts`, `settingsBlocker`,
`previewModel`), `goalForm.js`, `trackerDraft.js`; 07's `metricForm.js`,
`trackerMetrics.js`, `units.js`, `figures.js`; 08's `fieldPrivacy.js`
(`routeHold`, `privatePartsHold`, `ownFieldVisibility`), `areas.js`
(`areasWith`, `canJoinArea`), `hooks/usePrivateInputLocks.js`; 09's
`workout.js`; `constants/onboardingPresets.js#SEARCH_PRESETS`; the bench
`check-tracker-form` (run: 1382 of 1382 checks pass). Phase 8's settings
and New tracker parts have no artboard either (§12.3 item 14, C-203).

| Section | Change | Web source at HEAD |
|---|---|---|
| Header (scope, Read with, Contents) | Rows for the area page, the import sheet and `RouteFigure`; the hooks `useArea`, `useRemoteEntries` and the Phase 8 consumers; D-24 to D-28, spec §6's Phase 8 parts, §10.29 to §10.31, and the list of sections with no artboard; Contents items 3, 7 and 8 | `screens/area/*`, `screens/tracker/workout/*`, `screens/shared/RouteFigure.jsx`, `hooks/useArea.js`, `hooks/useRemoteEntries.js` |
| §1.1 | `NewAreaSheet.swift` and `NewAreaViewModel.swift` replace `FolderSheet.swift` and `FolderMenu.swift`; new `Area/` folder (`AreaRouteView`, `AreaView`, `AreaViewModel`, `AreaSheets`); `Shared/RouteFigureView.swift`; `Tracker/RouteHeadView.swift`, `MetricTilesView.swift`, `WorkoutPartsView.swift`, `RemoteEntriesReader.swift`; `Tracker/Workout/ImportSheet.swift`; the view model list gains `AreaViewModel`, `NewAreaViewModel` and 09's import model | `trackers/FolderTools.jsx`, `trackers/NewArea.jsx`, `area/*`, `tracker/*` |
| §1.2 | `/trackers?group=folder` is Grouped by area and may arrive with an area to show (Open on Trackers); your own folder's permalink opens the area's page (`.area(uri:)`), someone else's their profile, signed out the sign-in; the movers `openArea(_:replace:)` and `OverlayCenter.openImportSheet(_:)` | `app/nav.js#openArea`, `AREAS_PATH`, `app/RecordRoute.jsx`, `app/overlays.js#openImportSheet`, `area/Area.jsx` |
| §2.1 to §2.8 | Grouped by area: each heading a link to its page, the area metas and empty lines (`areaPrivateWords`), `In no area`, `+ New area`, the `Area` option; `folderGroups` over the parts (`parts:`, `privateRead:`, `partsLoading:`) with vectors; a workout row's reading (`27.5 km this week`), the viewer's units, metric lines under a row (`metricLines`, a private one left out while the parts load) with vectors; the heading's accessibility and the arrival from Open on Trackers | `trackers/Trackers.jsx`, `TrackerListRow.jsx`, `FolderTools.jsx`, `useTrackersView.js`, `hooks/useTrackerGroups.js`, `utils/boardGroups.js`, `utils/boardTiles.js#metricLines` |
| §3 (rewritten) | Was the folder sheet and its menu; now Areas: on the list (§3.1), New area in two steps over the 17 templates with `templateDraft`'s checklist and `You have {name}: it joins the area.` (§3.2), the area page's route resolution (§3.3), layout (§3.4), Edit with Move and Remove and Undo (§3.5), More and its three sheets with Delete's Undo through `restoreArea` (§3.6), states and accessibility (§3.7); every members write through 02's `setAreaMembers`; the lock line with `SPACE_COPY.notEncrypted` | `trackers/NewArea.jsx`, `area/Area.jsx`, `area/AreaSheets.jsx`, `hooks/useArea.js`, 08's `utils/areas.js`, `constants/areaTemplates.js` |
| §4.2, §4.4, §4.6 | The board grouped by area; a workout's `session` tile draws its newest route (`chart.route`, `RouteFigureView(size: .md, tone: .tint)`) in place of the rows; a form's and a workout's tile words with vectors; units; the board's context carries `partsState`; the inspector's metric rows (no route, no Best there) | `trackers/Board.jsx`, `BoardTile.jsx`, `utils/boardTiles.js` |
| §5.2, §5.4 | The board's share payload is composed again when the Units setting changes (the memo keyed on `viewerSystem()` and `viewerDid()`); a chart reading a private column waits (a `Loading` skeleton, 88×28) or says `Kept in your private space, which isn’t available here.` (`widgetReadsPrivate`) | `boards/BoardControls.jsx`, `boards/WidgetTile.jsx`, `utils/dashboard.js` |
| §7 intro, §7.2 | `Import` beside `Edit` on your own workout that isn't archived (label `Import {runs} from a file`), a workout in a space too; never on someone else's | `tracker/Tracker.jsx` |
| §7.3, §7.3.1, §7.3.2 | The body's order (13 items: the route head, the metric tiles, a workout's parts); how the tiles are computed and what yields to them; a tile's total wins over the month heading's; a workout's month metas; the column privacy line; vectors | `TrackerBody.jsx`, `utils/trackerPage.js`, `utils/trackerPageLog.js#columnPrivacyNote` |
| §7.4 | A workout's foot: `Log a {run}`, Same again in its sport's nouns, a private input `lockedOnce` | `TrackerFoot.jsx`, `utils/trackerPage.js#mainAction`, 08's `rowLocks.js` |
| §7.5 | The `Imported` flag; a workout's one-line row (`keepParts`) and its route thumbnail; the private-columns line (`privateHistoryNote`); the full history's title in a workout's count; vectors | `History.jsx`, `utils/trackerPage.js#historyItems` |
| §7.6 | A workout's head (`This week`, the distance, `{n} runs.`; a weekly reach and a streak) with vectors | `utils/trackerPage.js#heroModel`, `workoutWeek` |
| §7.8, §7.9 | States and accessibility for the tiles, the route and Import | `TrackerBody.jsx`, `MetricTiles.jsx`, `shared/RouteFigure.jsx` |
| §7.11 (new) | Metric tiles: the tiles under the head, rows in the inspector, the wait for private parts, `HOLD_WORDS`, `keepUnit` | `MetricTiles.jsx`, `MetricTiles.module.css`, 08's `usePrivatePartsHold` |
| §7.12 (new) | A workout's route: `RouteFigureView` (its boxes, tone, label), `RouteHead` and its placeholder, `latestRoute`, `useRouteHold`; no basemap | `shared/RouteFigure.jsx`, `TrackerBody.jsx#RouteHead` |
| §7.13 (new) | Import from a file: the sheet, `.fileImporter` for the web's file input, the status, the candidates, the problem lines, the one privacy sentence, the foot, the overlay held busy; I-76, I-77 | `tracker/workout/ImportSheet.jsx`, 09's `hooks/useWorkoutImport.js` |
| §8.3 | A linked step whose tracker's goal reads a private column waits for the parts (`held`): `Linked, still loading` or `Linked to {name}, kept in your private space, which isn’t available here`; every reader of a project passes `partsState`; vectors | `utils/project.js`, `utils/projectSteps.js`; the contexts in `Trackers.jsx`, `Board.jsx`, `Tracker.jsx`, `TrackerBody.jsx`, `TrackerFoot.jsx` |
| §8.5, §8.6, §8.7 (new) | `formBests` with vectors; the yields note; a workout's Best (`workoutBestRows`) with vectors | `TrackerBody.jsx#DatasetParts`, `WorkoutParts.jsx`, `utils/trackerPage.js` |
| §9.1, §9.3 | `useRemoteEntries` (the owner's entries for the tiles, `MAX_PAGES`, `partial`); metric tiles on someone else's page (`metricShownToOthers`, `viewerRows`) with vectors; `What it tracks` for a workout; `foreignCopy` drops the pin, the column visibility and the routes | `hooks/useRemoteEntries.js`, `tracker/RemoteTracker.jsx` |
| §12.1, §12.3 | Native additions (an area's Edit, Import from a file); item 10 extended; items 14 to 17 (no artboard, someone else's area, no map, a private value never on someone else's page) | the files above |
| §13, §13.1 | The bench list; the `BoardGroups`, `BoardTiles`, `TrackerPage`, `TrackerPageLog`, `Dashboard` and Projects rows; the Phase 8 row; `LineBreaks` (proposed); `NewAreaDraft` and `AreaEdit` replace `FolderSheetDraft`; the new screen constants (`NAME_MAX`, `AREA_*`, `UNDO_TTL`, the area's `GONE_*` and `UNRESOLVED`, `HOLD_WORDS`, `PENDING_HEIGHT`, `keepUnit`, `keepParts`, `ROUTE_HEIGHT`, `BOXES`, `MAX_PAGES`, `KIND_WORDS`) | as above |
| Header, Contents, §1.1 (part 2) | The settings and create rows name Metrics, a workout's columns and Routes, Measures, a column's Who can see it, Areas and the sport; Read with lists §10's and §11's Phase 8 parts as having no artboard; `MetricsSection.swift` and `WorkoutEditor.swift` in `TrackerSettings/`, the new views inside `DetailsFields`, `FieldsEditor`, `WhoFields`, `KindStepView` and `WhoStepView` | `tracker/TrackerSettings.jsx`, `settings/*`, `create/*` |
| §10 intro, §10.1 | Phase 8's settings parts have no artboard; section `metrics` (`Metrics`) after Goal; `metricsSectionOffered` and the note `Metrics are for amounts, counts, time and forms.`, with vectors | `TrackerSettings.jsx`, `settings/Sections.jsx`, 07's `metricForm.js` |
| §10.3 | The rail's row carries its metric lines (`details`, a private one left out while the parts load), `partsState` in the context, recomputed on the Units setting; a measured amount's card at its unit's places | `hooks/useTrackerSettingsPreview.js` |
| §10.4 | A workout's name placeholder (its sport's name); Sport (`SportField`, settings only) with `setSport` and its vector; Folders become Areas (`Areas`, `New area`, `An area`, `AREA_CHOICE_NOTES`, `AREA_NAME_PUBLIC_NOTE`, `spaceKind`, `partWritable`) | `settings/Sections.jsx#DetailsSection`, `DetailsFields.jsx`, `WhoFields.jsx#FolderChoice`, 05's `trackerForm.js` |
| §10.5 | How it's logged: a switch drops the measure and runs `metricsOnInputSwitch`; `A workout`; the `Measures` read row once logged. Unit and precision: `Measures` (`MEASURE_OPTIONS`, `fixed once you log`), `MeasuredUnit`, `Measure as {distance}` (never applied by itself), with the units and `recogniseUnit` vectors; quick picks in a measured unit with vectors; KindConfig's form props and `WorkoutEditor` | `settings/InputFields.jsx`, `FieldsEditor.jsx`, `PicksEditor.jsx` |
| §10.5.3 | A form column's Measures and measured Unit, a duration column's Unit (`min`, `h`, `s`), the three lock lines and read rows, a type change dropping the measure, and `Who can see it` (`ColumnVisibility`, `columnChoiceWords`, `COLUMN_UNAVAILABLE_NOTE`, `columnMovedNote`) with vectors | `settings/FieldsEditor.jsx`, `WhoFields.jsx#ColumnVisibility`, 05's `trackerForm.js` |
| §10.5.6 (new) | `WorkoutEditor`: the columns checklist with each sport's columns and units (metric and imperial vectors), each column's card (Unit pin in settings, Who can see it), the list's three names, Routes (`RoutesChoice`, `routeChoice`, `routesMovedNote`) with vectors | `settings/WorkoutEditor.jsx`, `WhoFields.jsx#RoutesChoice`, 05's `trackerForm.js` |
| §10.6 | `Goal on` replaces `What it measures` / `Measures`; a workout's count (`Runs`), its weekly-distance Reach and moving-time starts with vectors; `measuredStepper`; the moving-time hours pair (999) and range in minutes; the pace line never on a moving time; only a time tracker loses `in all`; `goalFromForm`'s third argument | `settings/GoalFields.jsx`, `hooks/useGoalForm.js`, 05's `goalForm.js` |
| §10.6.1 (new) | The Metrics section and editor: rows (name, reading, Move up and down, the announcement), the open row (Name, What it counts, Category, How, Over, the privacy line, Target and its three amount shapes, Remove with Undo), Add and its cap, with vectors over `--variant metrics` and `private-fields` | `settings/MetricsSection.jsx`, `MetricsEditor.jsx`, 07's `metricForm.js`, `trackerMetrics.js` |
| §10.8 | The columns-follow status line (`columnsFollowingTracker`, `columnsFollowWords`) with vectors | `settings/SharingSection.jsx` |
| §10.9 | A measured amount connects from scale 0 and stops measuring: the patch and the re-written goal, value metric targets, picks and bounds; `fields.goal` / `fields.metrics`; no `useWriteAccess` here | `hooks/useConnectionEditor.js` |
| §10.10 | The CSV with `partsState`; the private-columns and routes holds, which export waits, and `privateExportNote`'s words with vectors | `settings/MoreSection.jsx`, 08's `fieldPrivacy.routeHold` |
| §10.11 | `removedParts`' metrics and the `{stops}` words in the removal and leave sheets with vectors; `readyPrivateSpace` and its two toasts before the write; the areas' flips through the split, read with the parts; `adoptConnection(c, fields)`; the workout blockers | `TrackerSettings.jsx`, `hooks/useTrackerSettings.js`, 05's `trackerForm.js` |
| §11.2, §11.8 | A blocked press with no sport focuses the first sport card; sport, column and Routes cards as radio groups | `create/NewTracker.jsx`, `Steps.jsx` |
| §11.3 | Ten kinds (`A workout` / `Runs, rides, swims`; `A form` / `Lifts, meals`); `SportGrid` and `pickSport` with vectors; `A workout · Run`; `Pick a sport to continue`; ideas over `SEARCH_PRESETS` with vectors | `create/Steps.jsx`, `Create.module.css`, 05's `trackerForm.js`, `constants/onboardingPresets.js` |
| §11.4 | Measures in step 2; a form's column Who can see it drawn against the default; a workout's details; `Pick a column to continue` | `create/Steps.jsx`, `hooks/useCreateTracker.js` |
| §11.5 | `ColumnsFollowNote` under Who can see it; Areas' `spaceKind` and `partWritable` (the personal space Create will make); the one page's sport and its wait | `create/Steps.jsx`, `OnePage.jsx`, `hooks/useCreateTracker.js` |
| §11.6 | `Under it: …` in the preview's sentence with a vector; a workout's card, row and tile; a workout's route in the settings tile; metric lines under the settings row | `create/Preview.jsx`, `Create.module.css`, 05's `trackerForm.previewModel` |
| §11.7 | `readyPrivateSpace(true)` for a form with a private column; areas only through `canJoinArea` | `hooks/useCreateTracker.js` |
| §12.1, §12.3 (part 2) | Settings and New tracker additions (Metrics in `List` edit mode, the selects as menus, the sport grid scrolled into view); item 14 extended to §10 and §11; items 18 (the private space made on demand), 19 (a metric never dropped silently) and 20 (the not-encrypted sentence beside every private offer) | the files above |
| §13, §13.1 (part 2) | `TrackerForm` (the Phase 8 exports), `GoalForm` (`startOn`, `measuredStepper`, `MOVING_HOURS`), `ExportData` (`partsState`), the Phase 8 row (07's `metricForm` and `trackerMetrics`, 08's `areasWith`, `canJoinArea`); `SettingsWords` (proposed); `TrackerSettingsDraft`, `CreateTrackerState`, `GoalFormState`, `ConnectionEditorState` extended; the Metrics editor's state; constants `SECTION_IDS` (+ `metrics`), `MEASURE_*`, `DURATION_UNITS`, `AREA_NAME_PUBLIC_NOTE`, `PRIVATE_SPACE_*`, `readyPrivateSpace`, `fmt`, `nudges`, `measuredStepper`, `MOVING_HOURS`, `TARGET_ITEMS`, `MAX_HOURS`, `IMPLIED`, `ROUTES`, `cardStart` | as above |

**Vectors (Node 22, `TZ=Europe/London`, the benches' clock pinned at
18 Oct 2026 20:20, `units.setUnitsViewer({ system: 'metric' })` unless a
row says imperial; throwaway scripts outside the repo over the preview
fixture's variants):** the workout head, main action, tiles, yields,
Best, month meta, history rows, row reading and tile words for Running,
Cycling and Pool swims (`--variant workouts` / `routes`), and Run, Ride
and Strength (`--variant metrics`), in metric and imperial (`v1.mjs`,
`v8.mjs`); the head's reach and streak shapes (`v6.mjs`); the import
sheet's words and the area words, templates, privacy lines, `keepUnit`
and `keepParts` (`v2.mjs`, `v3.mjs`, recomputed in a one-liner for the
U+00A0 escapes); private-field tiles while the parts wait or can't be read
and the row lines (`v4.mjs`); grouped by area with Body's part, the
private read on and off (`v5.mjs`); `routePublicWords` metric and
imperial and `fileProblemLine` (`v7.mjs`); someone else's tiles
(`v9.mjs`); a linked step's hold (`v10.mjs`). Every vector the window
touched in §2.4, §2.5, §4.4, §7.3 to §7.6, §7.11 to §7.13, §8.3, §8.5,
§8.7 and §9.3 was recomputed.

**Vectors, part 2 (the same clock, zone, locale and Node; metric unless a
row says imperial, `SYS=imperial`; throwaway scripts outside the repo,
importing the HEAD utils):** `s1.mjs`: `metricsSectionOffered` per
substrate and input method, the Metrics option lists and problem words,
the dimensions' unit lists, `recogniseUnit` and `Measure as …`, quick
picks in a measured unit, `columnVisibilityChoice`, `columnChoiceWords`,
`columnMovedNote`, `columnsFollowWords` and `AREA_CHOICE_NOTES` (§10.1,
§10.4, §10.5, §10.5.3, §10.8, §11.5); `s2.mjs`: `KINDS`, each sport's
columns, units, default metrics, preview, goal bindings and weekly-distance
Reach in metric and imperial, the moving-time starts, the goal contexts,
`routeChoice` and `routesMovedNote`, the sport options, `setSport`,
`pickSport` and the idea search over `SEARCH_PRESETS` (§10.4, §10.5.6,
§10.6, §11.3, §11.6); `s3.mjs`, over the preview fixture's `--variant
metrics` and `private-fields` with the spaces on: each metric row's
meta and privacy line, the editor's options, `addMetric`, the rail's
`metricLines`, `removedParts` with `removalWords` and `stopsWords`
(§10.3, §10.6.1, §10.11); `s4.mjs`: `privateExportNote`'s six cases,
`targetOf`, `startTarget`, `setMetricTarget`, `editMetric`'s
`labelFollows`, `metricsOnInputSwitch` and the eighth `addMetric`
(§10.5, §10.6.1, §10.10). The bench `check-tracker-form` passed 1382 of
1382 at HEAD.

**Checked and unchanged.** `screens/boards/ArrangeList.jsx`,
`BoardSheets.jsx`, `ChartPicture.jsx`, `ChartSheet.jsx`,
`DashboardView.jsx`, `undoToast.js`; `screens/shared/LoadNotice.jsx`,
`MissingRecord.jsx`, `TrackerGlyph.jsx`; `screens/tracker/EntryImages.jsx`,
`TrackerSkeleton.jsx`, `focusRow.js`, `useTrackerName.js`, `game/*`,
`journal/*`, `project/*`, `time/*` (unchanged files; a project's steps
change only through `projectSteps.js`, §8.3); `screens/trackers/TrackersTop.jsx`,
`ViewSwitch.jsx`; `useTrackersView.js` (its header comment only); the
hooks `useOneTap`, `useDashboardBoard`, `useRemoteRecord`,
`useSpaceRecord`, `useTrackerClock`, `useProjectSteps`, `useGameMatch`,
`useJournalPhotos`. §1.3 to §1.5, §5.1, §5.3, §5.5 to §5.7, §6, §7.1,
§7.7, §7.10, §8.1, §8.2, §8.4, §9.2 and §9.4 needed no change.
Part 2: `settings/CategoryEditor.jsx`, `WordsEditor.jsx`,
`GameEditor.jsx`, `ConnectionFields.jsx`, `ConnectionSection.jsx`,
`Connection.module.css`, `Form.module.css`, `Settings.module.css`
(unchanged files); `hooks/useConnectionForm.js`,
`useTrackerSettingsReveal.js` (unchanged); `useTrackerDraft.js` (one
comment); `StepsEditor.jsx` (it only passes `partsState` to the linked
step's hold, §8.3). `utils/trackerSettings.js` changed only in helpers no
screen here calls (`settingsSummary`, `goalMeasure` through 05's
`goalText`, `fieldDetail`, `configLine`: 05's to port). The new
`hooks/useWriteAccess.js` has no caller in `src/screens` or the other
hooks at HEAD (03's to port; §10.9 says the connection editor does not
call it). §10.2, §10.5.1, §10.5.2, §10.5.4, §10.5.5 and §10.7 needed no
change.

**Not verified.** No Swift was compiled for this spec. No screen was shot
for this update (the area page, the tiles, the route and the import sheet
have no artboard, so the harness's `--variant areas`, `metrics`,
`private-fields`, `workouts` and `routes` shots are the reference when the
screens are built). The names this part takes from other specs follow the
brief's list of owners and the JS, and are to be reconciled when those
specs land: 11's `.area(uri:)` route, `openArea(_:replace:)`,
`OverlayCenter.openImportSheet(_:)`, the `.import` overlay and
`setOverlayBusy`; 02's `setAreaMembers`, `restoreArea`, `seedArea`,
`createArea`, `importWorkouts`, `routeWriteState`, `partsState`,
`useAreaPartsState`'s port; 07's, 08's and 09's ports of the utils named in
§13's Phase 8 row; 09's import model (called `WorkoutImportModel` here);
13's `ChallengeRow`, `UnreadRow`, `ChallengeIcon` and `useChallengeList`.
How VoiceOver reads a metric line under a row (§2.5) and a tile's note
with U+00A0 is reasoned from SwiftUI, not run.

Part 2: no Swift compiled and no settings or New tracker screen shot; the
harness's `--variant metrics`, `private-fields --spaces`, `workouts` and
`routes --spaces` shots of `…/edit[/:section]` and `/trackers/new[/all]`
are the visual reference (C-203). The Swift names this part takes
from other specs are to be reconciled when they land: 07's ports of
`metricForm` (`metricRowMeta`, `addMetric`, `editMetric`, `moveMetric`,
`startTarget`, `setMetricTarget`, `metricsOnInputSwitch`,
`metricPrivacyLine`), `trackerMetrics` (`metricOptions`,
`metricOptionId`) and `units` (`recogniseUnit`, `unitsForDimension`); 08's `fieldPrivacy` (`ownFieldVisibility`, `routeHold`,
`privatePartsHold`) and `areas` (`areasWith`, `canJoinArea`); 09's
`workout` (`SPORTS`, `workoutColumns`, `defaultMetrics`,
`weeklyDistanceGoal`); 02's `privatePartSpace`, `ensurePersonalSpace`,
`partsState` and `toggleFolderMember`; 01's `spaceUri.buildSpaceUri`.
`SettingsWords` (§13) is a proposed home for the screen copy helpers, not
a port of one JS file (C-204). The Metrics list's drag to reorder
(§12.1) and VoiceOver's reading of a Move announcement are reasoned from
SwiftUI, not run.

**Verification (adversarial), 2026-12-16.** A second reader checked both
parts against web `HEAD` (`git diff 71efad6 HEAD` over the scoped screens
and hooks; nothing in scope changed after `ddecb23`) and the binding
00-conventions: about 135 claims, about 75 in §1 to §9 and §13's
TrackerKit half and about 60 in §10, §11 and the update log. The vectors
were re-run with Node 22 (TZ=Europe/London, en-US) over the scoped JSX's
exports and 05's, 07's, 08's and 09's utils, including `--variant`-shaped
fixtures for metrics, private fields (spaces on), workouts in both unit
systems, routes and areas; every quoted string was compared with the JSX
byte for byte, U+2019 included. Corrected in place:
- §3.5: an edit row is at least 58 pt with padding 7/0/7/6 and a hairline
  under every row but the last (`Area.module.css`), not 52 pt.
- §3.5 and §13 `AreaEdit`: Move up and Move down are 05's
  `folders.moveMember(members, from, to, isShown)`, ported as
  `FolderMembers.moveMember(_:from:to:isShown:)`, not `boardGroups`'.
- §3.4 item 1: Edit and Done show unless the area is empty, so also when
  it only sets private trackers aside, and always while editing.
- §3.6: with nothing to add the Add sheet has no search field and no list,
  only `Everything you have is in this area.`; after Add the page
  announces `Added …` once the write is accepted and the sheet closes
  either way, no toast.
- §2.2: a nameless area's heading reads `Area` (08's `AREA_WORDS.one`).
- §1 (signed out): `Route.isPublic` is 11's `AppRoute.isPublic`.
- §7.5: the private-columns line rule covers `History` on the page and the
  inspector's `Recent` alike; a full history with nothing logged draws
  only `Nothing logged yet.`.
- §7.12: the decoder and projection are 09's `route.decodePolyline` and
  `route.projectRoute`, not `Route.*` (23's navigation enum is `AppRoute`;
  09 asked for this).
- §7.13 item 1: the picker is `.fileImporter` over 23's
  `WorkoutFileTypes.allowed`, read under security scope through 23's
  `PickedFiles.read` and 09's reader in `@concurrent` functions (00 §6.1);
  the type never decides the format (09's sniff).
- §7.13 item 4: the too-big line is never produced natively (09's
  C-177).
- Every `OverlayCenter.openImportSheet(trackerUri:)` is 11's
  `openImportSheet(_:)` (five places).
- §9.1: someone else's entries page until a page comes back with no cursor
  or no records.
- §10.1: natively the sections also hold 25's `health`, after
  `connection`; 00 §3.14's enum lacks `metrics` (a For 00 item below).
- §10.5.3: a measured column's Unit select replaces both the free-text
  unit and `How precise`; once logged the column shows the `Measures` read
  row and keeps the Unit select open.
- §10.5.6: the Swim vector's Average and Maximum heart rate read `· bpm`
  and Calories `· kcal`.
- §10.6.1: removing a time category asks nothing at Save (only columns and
  totals make Save ask); a metric on it is broken afterwards.
- §10.11: `adoptConnection` drops `dimension` and the unit pick only when
  a connection is written; `adoptConnection(nil)` leaves them.
- C-199 reworded: `@concurrent` functions (00 §6.1; 23's
  `PickedFiles.read`, 09's `WorkoutFileReader.read`), never a detached
  `Task`; applies to 09, 12 and 23.
- I-76 marked answered by 23 §6.18 (with the imported GPX
  declaration, not this file's first default) and I-77 settled by
  09's C-177; the import build-plan item now names 09's
  `WorkoutFileReader`, 23's `PickedFiles` and `WorkoutFileTypes`, not 03.

Still unverified: no Swift compiled and no screen shot on either side;
how 23's `WorkoutFileTypes` behaves in the Files picker on a device
(23's I-97, I-98) and whether the system resolves a type for
`fit` at all; the Swift names taken from 02, 07, 08, 09, 11 and 13, to
reconcile when those specs land; VoiceOver readings, reasoned from
SwiftUI. §10.6.1's category removal ports the web as it is: Save warns
for a removed column or total but not for a removed time category, whose
metric breaks with only its row's `Its category is gone` to say so;
whether that is meant is a question for the web, not a native change.

### Reconcile (2026-12-17: web ddecb23 → 2ac5180, and what the build found)

Read against `git diff ddecb23 2ac5180` of every web file this spec cites.
Changed there: `src/app/gate.js` (#172's `drawnPhase`, not ported, 11
§2.1), `src/app/overlays.js` (`openAccounts`, the `accounts` kind; 11's),
`src/constants/spaces.js` (`SPACE_COPY.alpha` in the Atmosphere's words;
12 doesn't quote it), `src/state/trackerStore.js` (the accounts helpers;
02's), `src/ui/tokens.css` (`--dur-reveal`; not ported),
`src/utils/shareBoard.js` (`TAGLINE`; 06's `ShareBoard.tagline`, not
quoted here), `src/app/OverlayHost.jsx` (the `accounts` kind; 11's),
`src/app/SyncStatus.module.css` (the boot reveal's words; 11's, not
ported), `src/ui/ListRow.module.css` (the rules beside a lit row; 10's
primitive, no change to how this file uses it), architecture.md (the
Accounts sheet, the boot reveal; rule 9, which this file cites,
unchanged), and spec.md, data-map.md and decisions.md (sign-in, the
accounts, spec §10.32; no row of 12's).
None of 12's screens reads `localStorage` or `sessionStorage`;
`tracker-last-clock` stays keyed by DID. What P9.1 (#173) asks of this
slice is the account change (§1.6, §10.11). The build: K1.3's `SpaceURI`,
K1.2's `SpaceType` and `personalSkey`, K1.4's `TrackerLabels` (its
`TrackerRef?` overloads K1.2's), and the rulings the other specs now hold
(09's renames, C-177, -7, -10; C-188, -2, -3, -5, -6;
C-174; C-165, -11; C-231, -4, -7; C-127;
C-197; C-222).

| Section | Change | Rests on |
|---|---|---|
| Contents | item 1 names the account change | P9.1 |
| §1.1 | `ImportSheet.swift` sits beside 09's `WorkoutImportViewModel.swift`; the view model list binds it (was `WorkoutImportModel`) | 09's For 00 renames, C-186 |
| §1.3 | the three `@SceneStorage` values go back to their defaults on an account change | 03 §2.2a, 11 §2.1 |
| §1.6 (new) | An account change: the web's reload, the same stores rebound in process and 11's restart of the shell, and what starts over here (the view models read the rebound store, the Trackers root's kept, not rebuilt; `TrackersViewState` and its scene storage, `BoardUndo`, the import sheet); the last clock kept by DID | `hooks/useAuth.js` and `SignIn.jsx` at `2ac5180`; 03 §2.2a; 02's C-127, 23 §6.1; 11 §2.1, C-197 |
| §2.4, §3.4 item 8 | `areaPrivateWords(n, partsLoading ? .loading : .unavailable)` | 08's `PartsHold`, C-174 |
| §2.5 | `TrackerLabels.colorIdOf(tracker)` is a `TrackerLabel` (`.grey` when none); a row's `details` is 10's `TrackerRowDetails?`; its spoken form | K1.4 (`Util/Labels.swift`; the `TrackerRef?` overload K1.2's); C-190, C-193 |
| §7.2 | Import's label resolves the sport once (`Workout.sportEntry(of:)`) | C-183 |
| §7.5 | Edit starts from the stored row, never Health's heart rate; the thumbnail's ring on iPad is `routeHole` `.canvas` | C-231; C-192 |
| §7.11 | the waiting tile is `Tile(valuePending: true)` | C-189 |
| §7.12 | `WorkoutRoute.decodePolyline` and `.projectRoute`; `RouteLine` takes `points`, `start`, `end` and `viewBox`; RouteHead's ring | 09 §3.2; C-188, C-192 |
| §7.13 | 09's `WorkoutImportViewModel`; `.fileImporter` over 23's `WorkoutFileTypes.allowed` (`WorkoutRoute.importAccept`), 23's `PickedFiles.read` to 09's `[WorkoutFileBytes]`, then `WorkoutFileReader.read`; the overlay-busy sentence gone; an account change closes the sheet; a row's route ring is `routeHole` `.sunken` | 09's For 00, C-186; 23 §6.18; 11 §2.8; C-192 |
| §10.6.1 | `MetricForm` calls take `system: store.unitsViewer.system` (`addMetric` `viewer:`); the rows are `MetricDef`s, compared with `==` | C-165, C-166 |
| §10.10 | both export files from stored rows, never Health's heart rate | C-231, 25 §7 |
| §10.11 | a Save on a workout read from Apple Health may go on to 25's link sheet (origin `.scope`); an account change over unsaved changes, I-79 | C-233, 25 §3.3; `TrackerSettings.jsx`'s `beforeunload`, `SettingsRows.jsx` (Accounts on You and Settings only); 11 §2.1 |
| §11.5 | the personal space's URI is `SpaceURI.build(authority:type:skey:)` | K1.3 (`Util/SpaceURI.swift`), K1.2 (`Model/Spaces.swift`) |
| §12.2 | Health points to 25 §7 and names its two hooks here, acting as the active account only; App Intents act as the account the app is in, another account's tracker refused | 25 §7, C-236; 03 §2.2a; C-222 |
| §12.3 item 9 | an account change empties the settings tab too (I-79) | P9.1 |
| §13 Phase 8 row | 09's Swift names: `WorkoutSubject` and `Sport` (C-183), `WorkoutRoute.*`, `WorkoutFileReader.read`, `WorkoutImportState` and `WorkoutImportViewModel` | 09 §3.2, C-183, C-186 |
| For 00 (above) | the `ImportSheet.swift` row; the import joins A5.8 at 09's placement; I-76 and I-77 closed | 09's build plan; 23 §6.18; C-177 |

Checked and already true: C-199 already says `@concurrent` functions,
never a detached `Task` (the 2026-12-16 verification). Historical lines in
the two logs above keep the names they used then (`WorkoutImportModel`,
`route.decodePolyline`, the overlay held busy).

Checked at the reconcile's verification: a probe package built against
TrackerKit (Swift 6.4.1) runs §11.5's call, `SpaceURI.build(authority:
"did:plc:abc", type: SpaceType.personal.nsid, skey: personalSkey)` →
`at://did:plc:abc/space/app.ethogram.personal/self` (the alpha's form;
`at:space/did:plc:abc/app.ethogram.personal/self` since C-290), and §2.5's,
`TrackerLabels.colorIdOf(nil as TrackerRef?)` → `.grey`.

Not verified: no other Swift was compiled, no Node vector re-run (no
figure or string this spec quotes changed at `2ac5180`) and no screen
shot. The account change (§1.6) is reasoned from 03 §2.2a, 02's
C-127, 23 §6.1 and 11 §2.1, not run: how `@SceneStorage` is reset,
and whether 11 takes I-79's default, are for the build. 25's
link-sheet hook is taken from 25 §3.3 and §7 as written.

### For 00 and the README

**New Swift files for 00 §4.**

App target (`ios/Tracker/Screens/`, owner 12; view models end in
`ViewModel`, C-25; app tests where a view model has logic of its own):

| Path | Contents | Suite |
|---|---|---|
| `Trackers/NewAreaSheet.swift` | New area: Start from, then the area (§3.2) | app UI, none |
| `Trackers/NewAreaViewModel.swift` | binds TrackerKit's `NewAreaDraft` to the store: `seedArea` or `createArea`, then `openArea` (§3.2) | covered by `NewAreaDraftTests` |
| `Area/AreaRouteView.swift` | resolves the URI: Waiting, NotHere, someone else's to their profile, the page (§3.3) | app UI, none |
| `Area/AreaView.swift` | the page: head, reading, members, Edit, the lock and set-aside lines (§3.4, §3.5) | app UI, none |
| `Area/AreaViewModel.swift` | port of `useArea` over the store and 08's rules (§3.4) | covered by `AreaEditTests` |
| `Area/AreaSheets.swift` | `AddToAreaSheet`, `AreaDetailsSheet`, `DeleteAreaSheet` (§3.6) | app UI, none |
| `Shared/RouteFigureView.swift` | a workout's route: decode, project, 10's `RouteLine` (§7.12) | app UI, none |
| `Tracker/RouteHeadView.swift` | the newest route under a workout's head, or its placeholder (§7.12) | app UI, none |
| `Tracker/MetricTilesView.swift` | a tracker's metric tiles, or rows in the inspector (§7.11) | app UI, none |
| `Tracker/WorkoutPartsView.swift` | a workout's Best (§8.7) | app UI, none |
| `Tracker/RemoteEntriesReader.swift` | port of `useRemoteEntries`: the owner's entries for the tiles, at most 100 pages (§9.1) | app tests, `RemoteEntriesReaderTests` (fake PDS: paging, `partial`, offline) |
| `Tracker/Workout/ImportSheet.swift` | the import sheet over 09's `WorkoutImportViewModel` (§7.13; that file is 09's, beside this one) | app UI, none |
| `TrackerSettings/MetricsSection.swift` | Metrics in a tracker's settings: the rows, the open row's editor, Target, Remove with Undo, Add (§10.6.1) | app UI, none (its rules are 07's `MetricForm` and `TrackerMetrics` suites) |
| `TrackerSettings/WorkoutEditor.swift` | a workout's columns checklist, each column's Unit and Who can see it, and Routes (§10.5.6) | app UI, none (its rules are `TrackerFormTests`) |

TrackerKit (`Sources/TrackerKit/Util/Trackers/`, owner 12, tests in
`Tests/TrackerKitTests/Util/Trackers/`):

| Path | Contents | Suite |
|---|---|---|
| `NewAreaDraft.swift` | New area's state: step, from, seeded, name, checklist, `blocker`, `goOn`, `back`, `tick`, `cleanName`, the make plan (§13) | `NewAreaDraftTests` |
| `AreaEdit.swift` | the pure half of `useArea`: the starting order, `drawnOf`, `add`, `remove` with Undo's index, `move` with its announcement, the names, `cleanDetails`, the delete count and words, the focus after a remove (§13) | `AreaEditTests` |
| `LineBreaks.swift` (proposed) | `keepUnit(_:)`, `keepParts(_:)` (§13) | `LineBreaksTests` |
| `SettingsWords.swift` (proposed) | the settings and New tracker copy helpers that live in screen files on the web: `removalWords`, `stopsWords`, `privateExportNote`, `detailWords`, `unitsByKey`, `unitChoice`, `nameExample`, `sportOptions` (§13) | `SettingsWordsTests` |

**Renames for 00 §5.**

- `Tracker/Screens/Trackers/FolderSheet.swift` and `FolderMenu.swift` →
  gone; `NewAreaSheet.swift` and `NewAreaViewModel.swift` in their place
  (00 §4's `Tracker/Screens/Trackers/` row).
- `Util/Trackers/FolderSheetDraft.swift` → `NewAreaDraft.swift` and
  `AreaEdit.swift`; suite `FolderSheetDraftTests` → `NewAreaDraftTests` and
  `AreaEditTests` (00 §4's TrackerKit row and the test-suite row).
- New app folder `Tracker/Screens/Area/` (owner 12).
- Part 2 renames no file. The views gaining parts keep their names
  (`DetailsFields`, `InputFields`, `FieldsEditor`, `GoalFields`,
  `WhoFields`, `MoreSection`, `KindStepView`, `WhoStepView`); only a label
  changes (the goal binding's `What it measures` / `Measures` becomes
  `Goal on`, §10.6).

**Canonical types for 00 §3.**

- 00 §3.14's `TrackerSettingsSection` gains `case metrics`, between
  `goal` and `checkins` (the web's `SECTION_IDS`: details, input, goal,
  metrics, checkins, sharing, connection, more), so `…/edit/metrics`
  parses in 11's `RouteParser` and the Metrics section can be opened by
  its address (§10.1). `health` stays native only, after `connection`
  (25). Applies to 11 and 12.

**Proposed cross-spec rulings.**

- **C-198.** A route is drawn with no basemap on iOS: no MapKit, no
  tiles, nothing fetched; a line in the tracker's colour with a start ring
  and an end dot, through 10's `RouteLine` (D-28 decision 3; the web's
  `RouteFigure`). Applies to 09, 10, 12 and 13's Friends card.
- **C-199.** Workout files are read off the main actor in
  `@concurrent` functions (00 §6.1; 23's `PickedFiles.read`, then 09's
  `WorkoutFileReader.read`, in place of the web's Web Worker; never a
  detached `Task`) and only previews cross back to the main actor;
  nothing read from a file outlives the sheet (never the snapshot,
  `UserDefaults`, the outbox, a URL or a toast). The picker is
  `.fileImporter(allowedContentTypes: WorkoutFileTypes.allowed,
  allowsMultipleSelection: true)`, each URL read under
  `startAccessingSecurityScopedResource()` and released. Applies to 09
  (its `routeFiles.js` port; 03 leaves that service to 09), 12 and 23.
  09 asks for this wording in its "For 00" renames; 23 §6.18 already
  says it.
- **C-200.** The area page, the metric tiles, a workout's route and
  the import sheet have no artboard; the build follows the JSX, spec.md §6
  and this spec, and the web harness's `--variant areas`, `metrics`,
  `private-fields`, `workouts` and `routes` shots stand in as the visual
  reference (12 §12.3 item 14).
- **C-201.** `keepUnit` and `keepParts` live in TrackerKit
  (`Util/Trackers/LineBreaks.swift`), so any screen that prints a figure
  with its unit keeps the unit on the figure's line with U+00A0; the views
  never insert the no-break space themselves.
- **C-202.** No field in an area's sheets takes focus on open on iOS
  (Edit details' Name, Add to {area}'s search), the web's touch rule
  (`mobileAutofocus`) as for every sheet in this spec; the one field that
  does is New area's Name after `Next` on Start empty, because that tap
  brought it in (`data-tap-focus`, §3.2).
- **C-203.** A tracker's settings and New tracker's Phase 8 parts
  (Measures and a measured Unit, Sport, Areas, a column's Who can see it,
  the workout editor and Routes, Metrics, the export notes, the sport grid)
  have no artboard; the build follows the JSX, spec.md §6 and 12 §10 and
  §11, and the harness's `--variant metrics`, `private-fields --spaces`,
  `workouts` and `routes --spaces` shots of `…/edit[/:section]` and
  `/trackers/new[/all]` stand in as the visual reference (extends
  C-200; 12 §12.3 item 14).
- **C-204.** The settings and New tracker copy helpers the web keeps
  in screen files (`removalWords`, `stopsWords`, `privateExportNote`,
  `detailWords`, `unitsByKey`, `unitChoice`, `nameExample`,
  `sportOptions`) live in TrackerKit (`Util/Trackers/SettingsWords.swift`),
  with vectors, so the views print them and never build the sentence.
- **C-205.** The personal space is made on demand only by a Save or a
  Create that needs it (a column or routes newly private, a new form with a
  private column), through `readyPrivateSpace` before any write that names
  it; where it can't be made nothing is written and a toast says why
  (`PRIVATE_SPACE_OFFLINE`, `PRIVATE_SPACE_UNAVAILABLE`). The store never
  makes it. Applies to 02 (`privatePartSpace`, `ensurePersonalSpace`), 03
  and 12 (§10.11, §11.7, §12.3 item 18).

**Owner questions.**

- **I-76.** How the import's file types are declared. **Answered by
  23 §6.18, not with this file's first default**: (a) plus (b)'s imported
  GPX declaration, `WorkoutFileTypes.allowed` (`UTType(importedAs:
  "com.topografix.gpx")` declared in the app's Info.plist, the 00 §1.3
  edit 11 that 23 proposes, then the types the system resolves for `gpx`
  and `fit`; FIT
  gets no declaration of its own), with `[.data]` as 23's fallback if a
  Mac check finds files greyed out (I-97, I-98). Closed by
  the reconcile (2026-12-17); nothing is left for the owner here.
  (This file's first options were (a) extensions at run time with a
  `.data` fallback, (b) Info.plist declarations, (c) `.data` and `.xml`;
  default (a).)
- **I-77.** The too-big line (`…: it’s too big to read in this
  browser.`). **Settled by 09's C-177 at this file's default (a)**:
  iOS never reads on the main actor, so it never prints the line and
  has no size cap. Whether to refuse a very large file anyway is 09's
  owner question I-70. Closed by the reconcile (2026-12-17).
- **I-78.** Heart rate's starting visibility in a new workout's
  columns (`hr`, `hrMax`). **Answered by the owner on 2026-12-27 (D-35):**
  it has none. The column's card opens with nothing chosen, and the step
  waits for a pick (§10.5.6, §11.4; 05 §2.3.25). In a challenge's clone,
  where nobody can be asked, it is Off your profile.
- **K2.9** (the screen specs' TrackerKit halves): 12 §13 now has
  `NewAreaDraft`, `AreaEdit` and `LineBreaks`, and drops `FolderSheetDraft`.
  `AreaEdit` needs 08's `areas.js` port first.
- **A5.6** becomes "Trackers list, areas on the list, New area, board (12
  §2 to §4, §3.1 and §3.2, without §4.6)": after 08's areas port and 02's
  `setAreaMembers`, `seedArea` and `createArea`.
- **New item after A5.6, A5.8 and A5.13:** an area's page (12 §3.3 to
  §3.7), which draws A5.6's tracker rows and A5.13's `ChallengeRow`.
- **A5.8** adds the metric tiles (§7.11), a workout's route head and parts
  (§7.12, §8.7), the private holds (§7.3, §8.3) and someone else's tiles
  (§9.1, §9.3): after 07's `TrackerMetrics`, 08's `fieldPrivacy` and 09's
  `workout` and `route` ports.
- **A5.8** also takes Import from a file (12 §7.13) with 09's W5
  `WorkoutImportViewModel` (09's placement; this file first proposed a
  new item after A5.8): after K3.6 (02's `importWorkouts`), 09's readers,
  import model and `WorkoutFileReader` (its `routeFiles.js` port), 23's
  `PickedFiles` and `WorkoutFileTypes`, and 11's `.import` overlay.
- **K2.9** also gains `SettingsWords` (12 §13, C-204) and the
  Phase 8 exports of `TrackerForm` and `GoalForm` (12 §13's rows), after
  07's `units`, `figures`, `trackerMetrics` and `metricForm`, 08's
  `fieldPrivacy` and `areas` and 09's `workout` ports.
- **A5.9** becomes "Tracker settings (12 §10), with Measures, Sport,
  Areas, a column's Who can see it, the workout editor and Routes, Metrics
  and the export notes": after 07's `metricForm` and `trackerMetrics`, 08's
  `fieldPrivacy` and `areas`, 09's `workout`, and 02's `privatePartSpace`,
  `ensurePersonalSpace`, `partsState` and `toggleFolderMember`.
- **A5.10** becomes "New tracker: the four steps and the one page, with A
  workout and its sport, Measures, a column's Who can see it and areas
  (12 §11)": after A5.9's ports.

Added by the reconcile:

- **New files for 00 §4**: none new from 12. The
  `Tracker/Workout/ImportSheet.swift` row above now reads "over 09's
  `WorkoutImportViewModel`"; that file
  (`Tracker/Screens/Tracker/Workout/WorkoutImportViewModel.swift`) is
  09's row, so 00 §4's `Tracker/Screens/Tracker/Workout/` row lists both,
  each with its owner.
- **Renames for 00 §5** (09's and the build's; 12 now uses them): 12's
  `WorkoutImportModel` → 09's `WorkoutImportViewModel` (app target);
  `route.decodePolyline`, `route.projectRoute` and `route.IMPORT_ACCEPT`
  (once `Route.*`) → `WorkoutRoute.decodePolyline`,
  `WorkoutRoute.projectRoute(polyline:…)` and `WorkoutRoute.importAccept`;
  01's `spaceUri.buildSpaceUri` → `SpaceURI.build(authority:type:skey:)`;
  `colorIdOf` → `TrackerLabels.colorIdOf(_:)`, a `TrackerLabel`, `.grey`
  when none.
- **Pitfall for 00 §6.4**: `@SceneStorage` belongs to the scene, not the
  account, and a switch rebuilds no view (02's C-127, 23 §6.1). An
  in-process account change (03 §2.2a) puts a screen's scene-stored
  values, and the state a tab's root holds (the root is not a path, so
  11 §2.1 doesn't empty it), back to their defaults (or keys them by
  DID), or the next account opens on the last one's board, grouping or
  inspector selection (12 §1.6). It adds to 11's "an account change is not
  a relaunch".
- **I-79 (new; SETTLED at (b), C-197, 2026-12-17). An account change
  over a tracker's settings with unsaved changes.** On iOS the page
  stays alive in its tab while the Accounts sheet (from You or Settings)
  switches, adds or signs out, and 11 §2.1 empties every tab's path, so
  the draft would go unasked. The web
  never has the page open behind its Accounts row, and its `beforeunload`
  guard asks before any reload over unsaved changes. Options: (a) the
  change drops the draft unasked (C-197 as written); (b) before 03's
  switch or sign-out runs, 11 asks each tab's top screen `canLeave()` and,
  for a settings page with unsaved changes, selects its tab and runs its
  leave question: `Keep editing` stops the change, `Discard` or a Save
  lets it go on. **Default (b).** Applies to 03 (the switch waits for the
  answer), 11 (C-197; its check-in setup asks on a tab switch, 11
  §7.1, so it is not in the same place) and 12 (§10.11). 11 and 03 have
  taken (b).
- **Changed**: I-76 and I-77 closed (23 §6.18; C-177).
  C-199 unchanged: 09's wording ("`@concurrent` functions", not "a
  detached `Task`") was already its text. No other C-new or I-new of 12's
  changed. Taken from others at this pass: C-165, -11; C-174;
  C-177, -7, -10; C-188, -2, -3, -5, -6; C-231, -4;
  C-127 (§1.6: the same stores rebound, the Trackers root kept);
  C-197 (§1.6); C-222 and C-236 (§12.2).
- **README build plan**: the import sheet joins A5.8 at 09's placement,
  and the "new item after A5.8" this file first proposed is withdrawn
  (the row above). 11's in-process swap item (C-197) also checks
  12 §1.6: after a switch the Trackers tab is the list grouped by
  check-in with no board or selection, and, at I-79's default, a
  settings page with unsaved changes asks first.

### Update (2026-12-17: web 7ad3c23, #177's rest and #176)

#177's rest (P9.2 and P9.3, D-30: a goal's pace, its checkpoints,
counting from a date and Start again) carried into this file's screens at
main `7ad3c23` (`src/` unchanged since). #176's own parts (P10's Books
and Films, D-31, and the scroll edges, spec §5) follow in the rows after
§13's first, from `git diff 3ecea517 7ad3c23e`; P10's own screens and
words are 14's, the scroll edges 10's (10 §6.5). Vectors: Node 22,
`TZ=Europe/London`, en-US, `now` pinned (17 Dec 2026 12:00 UTC for the
benches, `ARTBOARD_NOW` 18 Oct 2026 20:20 for the preview fixture);
scratch scripts in the session's `s09p10/12a/` (`pace-fixture.mjs`,
`plan-sections.mjs`, `plan-vectors.mjs` over the JSX's own extracted
source, `rows-bench.mjs`). The benches pass on main under London:
check-goal-pace 405 of 405, check-trackers 848 of 848 (it pins `TZ=UTC`
itself; its pace group gives the same words with London forced),
check-tracker-form 1459 of 1459. #176's rows: check-library 119 of 119 (it pins
`TZ=America/Los_Angeles` itself, now Thu 17 Dec 2026 18:30), the same
check-tracker-form and check-trackers runs, and the preview fixture's
`--variant library` at `ARTBOARD_NOW` (scratch `s09p10/12b/`:
`lib-fixture.mjs`, `refusal.mjs`, `remote.mjs`, `preview.mjs`,
`handbuilt.mjs`). The rows marked Reconcile apply the items other specs'
verifiers sent this file, and 04's settling of where the Goal section's
stepper helpers live (scratch `s09p10/reconcile/r12/`); the last nine
(from §1.2's row on) apply what the other specs' appliers left for this
file and the TrackerKit K2.2 build's Rollup corrections that name
§10.5.3 (scratch `s09p10/reconcile/f12/`). The rows marked Critic apply
the cross-spec critics' findings for this file (scratch
`s09p10/critic/fix/x12/`). The rows marked Update (2026-12-18, K2.2
wave 3) apply the TrackerKit build's corrections that name this file
(TrackerKit at `8075ecc8`, its 737 tests in 54 suites; scratch
`k3fold/f12/`); the rows marked Critic (2026-12-18, wave 3 fold) apply
the critic's findings on that fold (scratch
`k3fold/fix-12-screens-trackers.md/`).

| Section | Change | Rests on |
|---|---|---|
| Front matter | Update (2026-12-17, web `7ad3c23`): the file follows `7ad3c23`; where the pace reaches these screens; Read with gains D-30, spec.md §6 "Pace toward a goal", §7 "Pace words", §10.33 and `--variant pace` | `9c1794f` (#177) |
| §1.1 Files | Update (2026-12-17, web `7ad3c23`): `GoalPlanView.swift` (§7.14), `GoalPlanFields.swift` (§10.6), `TrackerFigure`'s mark; the goal form also drives the plan | `TrackerBody.jsx#GoalPlan`, `GoalPlanFields.jsx` |
| §2.5 A row | Update (2026-12-17, web `7ad3c23`): ` · {pace}` after the figure through 05's `paceClause` (§2.5.14, §2.13.2), when it says nothing, a total counting from its start; vectors from check-trackers line 1583, check-goal-pace line 602 and the fixture | `boardTiles.js#rowReading`, `trackerPage.js#paceClause` |
| §4.4 A tile | Update (2026-12-17, web `7ad3c23`): the pace on a tile (after ` to go` / ` to lose`, else the note or caption, and the summary), not for another week or an archived tracker; `since {Nov 1}` in place of `so far`; vectors | `boardTiles.js#tileModel` (05 §2.13.1) |
| §4.6 The inspector | Update (2026-12-17, web `7ad3c23`): the bar's mark, and Pace and Checkpoints compact (rows `.sm`) | `TrackerBody.jsx` |
| §7 intro, §7.2 | Update (2026-12-17, web `7ad3c23`): the head's `progress.mark` (10's `SolidHero`, `ProgressBar(mark:)`), the pace note | `trackerPage.js#heroModel` (05 §2.5.2) |
| §7.3 The body | Update (2026-12-17, web `7ad3c23`): item 7 `GoalPlanView` (not a project), items renumbered 8 to 14; the tiles skip `[figureSpec(head), planFigureSpec(tracker)]`; check-goal-pace line 637 | `TrackerBody.jsx`, `MetricTiles` skip |
| §7.3.2 About rows | Update (2026-12-17, web `7ad3c23`): the Goal row ends with the plan's span | 04's `goalClause` (§2.10), check-goal-pace lines 382 and 469, the `--variant pace` fixture |
| §7.6 The head | Update (2026-12-17, web `7ad3c23`): `Since {Oct 9}`, the mark, the pace notes; "A number goal with a pace" with the fixture's and check-goal-pace line 286's vectors | `heroModel`, 04's `GoalPace.paceNote`, `paceMark` |
| §7.11 Metric tiles | Update (2026-12-17, web `7ad3c23`): a tile repeating the plan's figure is left out (`planFigureSpec`) | 05 §2.5.14 |
| §7.14 (new) | Update (2026-12-17, web `7ad3c23`): Pace and Checkpoints: the hold, the sections, the rows, Start again (Undo) and Add; vectors from the fixture and check-goal-pace lines 286, 570 and 791 | `TrackerBody.jsx#GoalPlan`, 05's `goalPlanSections` |
| §9.3, §9.4 | Update (2026-12-17, web `7ad3c23`): someone else's tracker and the signed-out page say no pace and no checkpoints; the Goal row's span | `RemoteTracker.jsx`, spec §10.33 |
| §10 intro, §10.1 | Update (2026-12-17, web `7ad3c23`): the plan and the blockers have no artboard; Add a checkpoint opens the Goal section with a one-shot `RouteHints` request, used once (a Discard adds no other) | `TrackerSettings.jsx` (`?add=checkpoint`, `addUsed`) |
| §10.6 Goal | Update (2026-12-17, web `7ad3c23`): any form's rebinding restarts on a column read another way; `TIME_HOURS`; a count's noun; Over's `in all` for every tracker and Averaged over's `in all`; the plan's span on the card's line; the `GoalFields` signature; the app's view model named `GoalFormViewModel` where 04's `GoalFormModel` is cited beside it (C-25); new "The plan": Counts, By when, Checkpoints, Add, Remove (Undo), the one-shot add, `look`, `current`, the example names, with vectors | `GoalFields.jsx`, `GoalPlanFields.jsx`, `Form.module.css .onCard`; 04 §2.9; check-goal-pace lines 310, 351, 382, 469; check-tracker-form lines 2066, 2085 |
| §10.9 | Update (2026-12-17, web `7ad3c23`): connecting a measured amount moves the checkpoints too; a free amount saved at another precision rescales its goal and its value metrics' targets; vectors | `useConnectionEditor.js`; check-goal-pace line 363 |
| §10.11 | Update (2026-12-17, web `7ad3c23`): Save's last blocker, `Fix the marked checkpoint to save` / `Fix the {2} marked checkpoints to save` | `trackerForm.js#checkpointBlocker`; check-goal-pace line 371, check-tracker-form line 2125 |
| §11.5 | Update (2026-12-17, web `7ad3c23`): the goal step draws the plan without entries or an add request, and blocks Next on a marked checkpoint; `reachableStep` stops there; the step list's value carries the span | `trackerForm.js#stepBlocker`, `reachableStep`, `createBlocker` |
| §12.3 item 14 | Update (2026-12-17, web `7ad3c23`): P9.2's parts have no artboard; the `--variant pace` shots stand in (not with `library`); spec §10.33's open points | spec.md §6, §7, §10.33; check-preview-social line 2152 |
| §13, §13.1 | Update (2026-12-17, web `7ad3c23`): the P9.2 suites; `BoardTiles`, `TrackerPage`, `TrackerForm`, `GoalForm` rows; `GoalFormState` gains the plan's state and helpers; `ConnectionEditorState` the checkpoints and the free amount; the `GoalFields.jsx` and `GoalPlanFields.jsx` constants | the web files above |
| Front matter | Update (2026-12-17, web `7ad3c23`): `src/screens/library/*` in the scope table as 14's; where Books and films reach these screens; Read with gains D-31, spec.md §5 "Scroll edges", §6 "Books and films", §10.34, §10.35, `--variant library` and 14 | `3ecea517..7ad3c23e` (#176) |
| §1.1, §1.2 | Update (2026-12-17, web `7ad3c23`): 14's `Library/` folder under `Tracker/`; About's `Kept in`; no new 12 file for P10 (the twelve web files #176 touched, and where the scroll edges sit); `/trackers/new` with `?kind=auto`, `?kind=books` or `?kind=films`; `OverlayCenter.openLibrarySheet(_:uri:film:)` (`.library`, needs an account) | `NewTracker.jsx`, `overlays.js` (`OVERLAY_NEEDS_ACCOUNT`) |
| §2.5 A row | Update (2026-12-17, web `7ad3c23`): a Books or Films tracker with no goal reads `{5} books this year`, `None finished this year`, `Nothing finished yet` (Films `watched`), never ` · automatic`; the `library` one tap, `Add` / `Log` as words, opening the library sheet; vectors from check-library line 360 and the fixture | `boardTiles.js#rowReading`, `oneTap.js`, `TrackerListRow.jsx`, `useOneTap.js` |
| §4.4 A tile | Update (2026-12-17, web `7ad3c23`): the library tile: kind text, `5` `books this year`, note `1 this month`, no chart, no action, its summary; vectors | `boardTiles.js#tileModel`, `library.js#libraryTile` |
| §4.6 The inspector | Update (2026-12-17, web `7ad3c23`): a library's compact body (no month, no Recent, no shelf; About's `Kept in`) and foot `Add a book` / `Log a film`; the body fades through `InspectorPanel`'s scroll edges | `TrackerBody.jsx`; 10 §6.5 |
| §7 intro, §7.2 | Update (2026-12-17, web `7ad3c23`): a library shows its shelf or diary in place of the month, week and history; the phone foot through 10's `.scrollFoot` (the 32 pt fade, no arrow); the iPad rail's `LibraryPartsView` | `Tracker.jsx` (`ScrollFoot`), `TrackerBody.jsx#TrackerHistorySection` |
| §7.3, §7.3.2 | Update (2026-12-17, web `7ad3c23`): item 8 `LibraryPartsView` (14 §6), items renumbered 9 to 15, the month, NumberWeek and History not for a library; `Counts` only when not a library, and the new `Kept in` row | `TrackerBody.jsx`, `LibraryParts.jsx` |
| §7.4, §7.5 | Update (2026-12-17, web `7ad3c23`): the foot's `Add a book` / `Log a film` → `openLibrarySheet`, after the archived check, no quick pick; no History or Recent for a library, and `…/log` says `Books logs itself from your Bookhive books, so there’s nothing to log by hand.`; vectors | `trackerPage.js#mainAction`, `TrackerFoot.jsx`, `trackerPageLog.js#refusalFor` |
| §7.6, §7.8 | Update (2026-12-17, web `7ad3c23`): the library head `This year`, `{5}`, `books`, `{1} this month.` with its notes; vectors from check-library line 325 and the fixture; the Books or Films state | `trackerPage.js#heroModel`, `library.js#libraryHero` |
| §8.4, §8.6 | Update (2026-12-17, web `7ad3c23`): the scorecard's rounds table and the cricket board scroll sideways with `.scrollEdges(.horizontal)`; NumberWeek never for a library | `Scorecard.jsx` (`useScrollEdges('x')`), `TrackerBody.jsx` |
| §9.3 | Update (2026-12-17, web `7ad3c23`): someone else's Books or Films reads `What it tracks` · `An amount`, with no `Kept in` and no shelf; Track this too keeps the connection, re-stamped; both open in §12.4 | `RemoteTracker.jsx`, `trackerStore.js#copyTracker` |
| §10 intro, §10.1, §10.3 | Update (2026-12-17, web `7ad3c23`): From another app is 14's `LibrarySectionView` for a library; About's `Kept in` opens it; the Save bar through `.scrollFoot`, `canvas` on iPad | `TrackerSettings.jsx`, `Settings.module.css` `.save` |
| §10.4, §10.5 | Update (2026-12-17, web `7ad3c23`): the name's example `Books` / `Films`; no `What the check-in asks` for anything that logs itself; How you log it reads `Kept in Bookhive` / `Kept in Popfeed` with no lock line; no kind fields in settings | `DetailsFields.jsx`, `InputFields.jsx`, `trackerForm.js#inputWords`; check-tracker-form line 89 |
| §10.7, §10.9 | Update (2026-12-17, web `7ad3c23`): a library has no Check-ins section and nothing on the page says why; `LibrarySectionView` (`Kept in`, `Counts`, `Count the books you’ve already finished`); the two new known sources; a hand-built connection matching a library's is one, and New tracker's draft flips; `useWriteAccess`'s one caller is 14's sheet | `TrackerSettings.jsx`, `LibrarySection.jsx`, `connection.js#KNOWN_SOURCES`; scratch `handbuilt.mjs` |
| §11.1, §11.2 | Update (2026-12-17, web `7ad3c23`): `kind: .books` or `.films` and `?kind=books` or `?kind=films`; the flow's foot through `.scrollFoot(hint: step)` (the indicator flashes on each step), `canvas` on iPad | `NewTracker.jsx`, `Create.module.css` `.foot` |
| §11.3, §11.4 | Update (2026-12-17, web `7ad3c23`): twelve kinds, `Books` / `Kept in Bookhive` and `Films` / `Kept in Popfeed` after `A game`; what picking one sets; Details' `LibraryDraftFields` (14 §9) with no check-in card preview; vectors from check-tracker-form lines 49 and 89 and `preview.mjs` | `trackerForm.js#KINDS`, `pickLibrary`, `Steps.jsx` |
| §11.5 to §11.7 | Update (2026-12-17, web `7ad3c23`): no check-in and no `A private space` for a library; the preview's `Add` / `Log` and `Fills in once it’s made`; Create brings in the past (or defers it offline), `auto` from `logsItself`, never in a space | `useCreateTracker.js`, `trackerForm.js#previewModel`, `useTrackerDraft.js` |
| §12.1 | Update (2026-12-17, web `7ad3c23`): a library's context-menu `Log` is its foot's words and opens 14's sheet | §7.4 |
| §12.3 item 14 | Update (2026-12-17, web `7ad3c23`): P10's parts have no artboard; the `--variant library` shots (`detail:Books`, `detail:Films`, `settings:Books`, `/trackers`, `/trackers/board`, New tracker's `Books`), never with `pace`; spec §10.34's open points; the scroll edges are 10's | spec.md §5, §6, §10.34, §10.35; `scripts/preview/README.md` line 1648 |
| §12.4 | Update (2026-12-17, web `7ad3c23`): three open lines, the port following the web: someone else's Books or Films, Track this too copying the connection, a hand-built connection that matches a library's | the #176 inventory |
| §13, §13.1 | Update (2026-12-17, web `7ad3c23`): `OneTap`'s `library` action; `BoardTiles`' and `TrackerPage`'s library branches over 14's `Library`; `TrackerForm`'s twelve `KINDS`, `logsItself`, `inputWords`, `createBlocker`, `previewModel`; `KNOWN_SOURCES`' two; `nameExample`'s library name; `KIND_WORDS`' row notes `An amount` | the web files above |
| §2.5, §7.14 | Reconcile (2026-12-17, web `7ad3c23`): the hold is 04's `ProjectModel.goalPartsHold(_:entries:partsState:)` (04 §3.8), where it read `Project.goalPartsHold` | 04 §3.8; the r04 report |
| §7.3 | Reconcile (2026-12-17, web `7ad3c23`): the tiles' skip in Swift, `(TrackerPage.figureSpec(…, where: .head, running: nil, …) ?? []) + [TrackerPage.planFigureSpec(tracker, cal:)].compactMap { $0 }`: `figureSpec` gives `[FigureSpec]?` and ignores the live seconds, `planFigureSpec` one `FigureSpec?` (nil for a number goal) | 05 §2.5.14, §3; `TrackerBody.jsx` line 395, `trackerPage.js#figureSpec`; the 05v item |
| §7.14 | Reconcile (2026-12-17, web `7ad3c23`): `pace.rows` is `[]` past the date, for a met plan whose `reachedOn` doesn't print (C-237: the web throws a `TypeError`) and with `again` alone; Start again calls `GoalPace.startAgainGoal(tracker, now:, cal:)`, and nil or the same goal writes nothing and toasts nothing; the toast's words are 05's `TrackerPage.goalRowWords(after, now:, cal:, locale:, viewer:)` (05 §2.5.1), not 04's | `TrackerBody.jsx#GoalPlan`, `goalPace.js#paceRows`, `trackerPage.js#goalPlanSections` at `7ad3c23`; 04 §2.21, §3.12; 05 §2.5.1, §2.5.14; the 04v and 05v items |
| §10.9 | Reconcile (2026-12-17, web `7ad3c23`): `LibrarySectionView`'s `headingLevel` stays at 14 §6.5's default 2 (the web passes none) and `bare` is true on a lone section's page; what rides in `fields` as 07 fact 23 gives it (nil with no new shape; else the input method, unit and precision, `goal` whenever the goal has a type and isn't a count goal, a streak's as an unchanged copy, and `metrics` on the targets each branch reads), where it said "neither key when nothing was re-written" (the hook's own comment, which its code doesn't follow); five vectors | `useConnectionEditor.js` lines 161 to 256, `TrackerSettings.jsx` line 239, `LibrarySection.jsx` at `7ad3c23`; 07 fact 23; 14 §6.5; r12 `conn.mjs` (0607v's, re-run); the 0607v and v14-model items |
| §10.11 | Reconcile (2026-12-17, web `7ad3c23`): `adoptConnection` takes `fields`' input method, unit (an empty one clears the draft's) and precision, and `goal` and `metrics` whenever `fields` carries them, into the draft and its baseline; the goal form starts over for a streak's unchanged copy too | `useTrackerSettings.js#adoptConnection` lines 327 to 359 |
| §11.4 | Reconcile (2026-12-17, web `7ad3c23`): `LibraryDraftFields(library:, backfill:)` as 14 §9.7 declares it (the draft's `Library.libraryOf(substrate:connection:)` and its `connectionBackfill`, on at the start from `pickLibrary`) | 14 §9.7; `LibraryDraftFields.jsx`, `trackerForm.js#pickLibrary` |
| §13, §13.1 | Reconcile (2026-12-17, web `7ad3c23`): `GoalFields.jsx`'s `fmt`, `nudges`, `measuredStepper`, `startGoal`, `startOn`, `readsAs` and `MOVING_HOURS` are 12's, in `GoalFormState` (`Util/Goals/GoalFormState.swift`); the `GoalForm` row (04's `Util/Goals/GoalForm.swift`) ports `goalForm.js` alone | 04 §2.9 (r04's decision); 00 §4.1, C-204; `GoalFields.jsx`, `MetricsEditor.jsx` line 48 |
| §13, this log | Reconcile (2026-12-17, web `7ad3c23`): three table cells this round wrote held a pipe inside code (`TrackerPage`'s `mainAction` label, and the `?kind=` lists in the §1.1, §1.2 and §11.1, §11.2 rows), which splits a Markdown table's row; reworded with "or" | the rows' pipe counts |
| §7.2, §7.3, §7.5, §10.6, §11.3, §11.5, §8.4 | Reconcile (2026-12-17, web `7ad3c23`), checked and unchanged: `LibraryPartsView(tracker:headingLevel:)` in the body (a library, `history`, not compact, `editable`) and the iPad rail at level 2, as 14 §6.1; the plan's fields read `GoalPace.maxCheckpoints`, `dayText` and `GoalFormModel`; the twelve kinds, `?kind=books` and `?kind=films`; the who step offers no `A private space` for a library (`useCreateTracker.js` lines 77 to 87: its `spaces` is null for one), so 05's "the who step still draws A private space" is not carried; `.scrollFoot` and `.scrollEdges(.horizontal)` as 10 §6.5 | `TrackerBody.jsx` lines 378 to 436, `useCreateTracker.js`, `WhoFields.jsx#VisibilityChoice` at `7ad3c23`; 14 §6.1, §6.5, §9.7; 10 §6.5; the v14-screens, small-v, 05v and 101113v items |
| §1.2 | Reconcile (2026-12-17, web `7ad3c23`): the movers name `openTrackerSettings(uri, section:, addCheckpoint:)`, `addCheckpoint: true` with `section: .goal` being the page's `Add` and `Add a checkpoint` | 11 §1.2; 00 §3.14; `TrackerBody.jsx#GoalPlan` line 180; the r11 item |
| §7.14, §10.1 | Reconcile (2026-12-17, web `7ad3c23`): `Add` and `Add a checkpoint` call `openTrackerSettings(uri, section: .goal, addCheckpoint: true)`, which inserts the URI into 11's `RouteHints.addCheckpoint` (a `Set<String>`) as it pushes the Goal section; a received `…/edit/goal?add=checkpoint` inserts the same (11 §1.3); another section, or no router yet, sets nothing; the settings view takes it once as it appears, `hints.addCheckpoint.remove(uri) != nil`, only for `.goal` | 11 §1.2, §1.3; 00 §3.14; `TrackerSettings.jsx` lines 106 to 108; the r11 items |
| §2.5, §13, verification log | Reconcile (2026-12-17, web `7ad3c23`): the one tap's Swift is `OneTap.action(for:entries:running:now:cal:)` (05 §2.17), with the row's minute `now` and no default, where it named `OneTap.oneTapFor(tracker, entries, running)`; the verification log's one-tap conflict is marked settled | 00 §5's rename table (row 12); 05 §2.17; C-31; the r05 item |
| §7.3.2, §9.3, §13 | Reconcile (2026-12-17, web `7ad3c23`): the Goal row of your own and someone else's tracker calls 05's `TrackerPage.goalRowWords(_:now:cal:locale:viewer:)` with the page's `now` (no default; the web reads the real clock); §13's `TrackerPage` row names it | 05 §2.5.1; `TrackerBody.jsx` line 235, `RemoteTracker.jsx` line 253; C-31; the r05 item |
| §7.13, §8.2, §8.4 | Reconcile (2026-12-17, web `7ad3c23`): the import sheet's gone, archived or not-a-workout state, the photo viewer with one photo and the match sheet keep the head's × beside the foot's `Close`; both close, and the foot's carries `.keyboardShortcut(.cancelAction)` (with several photos, no foot `Close`, the × carries it) | 10 §9.7's foot `Close` rule; `ImportSheet.jsx` lines 52 to 63, `PhotoViewer.jsx` lines 78 to 108, `MatchSheet.jsx` lines 63 to 75, `Sheet.jsx` (`showClose = true`) at `7ad3c23`; the r10 item |
| §8.3 | Reconcile (2026-12-17, web `7ad3c23`): `resolveMilestones` is 04's `project.js` (`ProjectModel`, 04 §3.8), over its `ProjectModel.goalPartsHold(_:entries:partsState:)`, which asks 08's `privatePartsHold`, where it named 05's `project.js` and 08's `goalPartsHold` | `project.js` lines 23 to 46 at `7ad3c23`; 00 §4.1 (`Util/Project/Project.swift`, owner 04); 04 §3.8; the r04 item's name |
| §10.5.3 | Reconcile (2026-12-17, web `7ad3c23`): a total's check is 04's `DatasetSchema.isValidExpr(_:fieldKeys:)` over `numericFieldKeys`, on the trimmed expression when it isn't empty, where it named `RollupParser.isValid`; the editor's own sentence is all a bad total shows, and `RollupParseError`'s message is never drawn; five vectors | `FieldsEditor.jsx#Total` lines 350 to 387, `dataset.js#isValidExpr` line 261, `analytics.js#parseRollupExpr` at `7ad3c23`; 04 §2.8.3, §3.8; the TrackerKit K2.2 final report's Rollup corrections (`tk3/final/report.md`); scratch `reconcile/f12/rollup-editor.mjs` |
| §13 | Reconcile (2026-12-17, web `7ad3c23`): the `GoalFormState` bullet names its file, `Util/Goals/GoalFormState.swift` (owner 12), where the stepper helpers and `planLook` sit | 00 §4.1; 04 §2.9; the r04 item |
| §10.9, §13, §13.1, §2.5, §7.14 | Reconcile (2026-12-17, web `7ad3c23`), checked and unchanged: the `GoalForm` row lists `goalForm.js` alone and §13.1 puts `fmt`, `nudges`, `measuredStepper`, `startGoal`, `startOn`, `readsAs` and `MOVING_HOURS` in `GoalFormState`; §2.5 and §7.14 read `ProjectModel.goalPartsHold`; §10.9 states 07 fact 23's `fields` with no "neither key" left; Start again's toast reads 05's `goalRowWords` with the page's `now` (all applied by the rows above this pass's) | the r04, rREADME and r05 items |
| §12.3 item 14, For 00 and the README | Critic (2026-12-18): the `--variant pace` shots are five, `detail:Run`'s `tracker-run-pace` after the four, Run's weekly total drawing no pace, as the bench names them and 00 C-200 lists them | check-preview-social.mjs lines 2152 to 2153; `scripts/preview/fixture.mjs` Run's goal (`period: 'week'`, `scope: 'current'`); `goalPace.js#buildsOverTime` line 115; 00 C-200 |
| §1.2, this log, For 00 and the README | Critic (2026-12-18): the mover is `OverlayCenter.openLibrarySheet(_ trackerUri: String, uri: String? = nil, film: FilmWork? = nil)`, as 11 §1.2 and 00 §3.14 declare it, which these screens call with the tracker's URI alone; the §1.1, §1.2 row and #176's "Other specs must carry" bullet name it `openLibrarySheet(_:uri:film:)` | 11 §1.2; 00 §3.14; `overlays.js#openLibrarySheet` at `7ad3c23` |
| §10.4, §11.7 | Critic (2026-12-18): the Swift call is 05's `TrackerForm.logsItself(kind: TrackerForm.kindOf(draft))`, with the `kind:` label 00 §5 fixes (never C-8's `Connections.logsItself(_:device:)`) | 05 §3 (`TrackerForm`); 00 §5; `DetailsFields.jsx` line 74, `useCreateTracker.js` line 90 |
| §10.9 | Critic (2026-12-18): a hand-built connection that matches a library's is open in this file's §12.4 and 14 §11 (14 has no §12) | 12 §12.4; 14 §11 item 3 |
| For 00 and the README | Critic (2026-12-18): P9.2's "Other specs must carry" bullet asks 10 for `ProgressBar(mark:)` and `SolidHero`'s `progress.mark` alone; the `.onCard` card is `settings/Form.module.css`'s, a screen's style §10.6 draws itself, and 10 carries no such primitive | 10's update log (`7ad3c23` round: "Not this file's: the `.onCard` card"); 12 §10.6 "The plan" item 3 |
| Front matter, §7.14 | Critic (2026-12-18): an Undo toast's action is `ToastAction(label: "Undo", perform:)`, the label 00 §3.12 and 02 §3.8 declare (00 §5 maps `tone:` and seconds, not `run:`) | 00 §3.12; 02 §3.8 |
| §10.6 | Critic (2026-12-18): the checkpoint Remove toast's action is `ToastAction(label: "Undo", perform:)` too, the one init 00 §3.12 and 02 §3.8 declare (`perform:` has no default), its `perform` the Undo item 5 states | 00 §3.12; 02 §3.8; `GoalPlanFields.jsx#remove` lines 170 to 190 at `7ad3c23`; the fourth-pass critic's J1 |
| §10.6 "The plan" item 3, §13 | Update (2026-12-18, K2.2 wave 3): the marks are 04's `GoalFormModel.checkpointIssues(_:_:now:)` as built: no `detail:` argument, one `GoalPace.CheckpointIssue` per row (`issue`, and `prior` with `order`), the JS's `{ detail: true }`, the plain list `.map(\.issue)`; §13's `GoalForm` row says the same in place of `checkpointIssues` (`detail:`) | `GoalForm.swift` lines 842 to 855 and `GoalPace.swift` lines 257 to 267 at `8075ecc8`; `GoalFormTests.whatTheEditorMarksAndWhereAddStarts`; `goalForm.js#checkpointIssues` lines 414 to 420 and `GoalPlanFields.jsx` line 127 at `7ad3c23` (Node 22, `TZ=Europe/London`, `now` 17 Dec 2026 12:00 UTC: the plain list `["past","late","",""]`, with `detail` `[{"issue":""},{"issue":"order","prior":12}]`; scratch `k3fold/f12/issues.mjs`); 04 §3.5; the build's final report, items 23 and 41 |
| §13 | Update (2026-12-18, K2.2 wave 3): the `GoalForm` row names `resolveBinding` and `bindingOptions` with the JS's fourth argument, the `tracker`, in Swift `tracker: TrackerRef?` or C-183's `subject: WorkoutSubject?`; neither runtime has a `spec:` argument there | `goalForm.js#resolveBinding` line 140 and `#bindingOptions` line 161 at `7ad3c23` (the same at `ddecb23`); `GoalForm.swift` lines 392 to 445 at `8075ecc8`; 04 §3.5; C-183; the build's final report, item 24 |
| §13 | Update (2026-12-18, K2.2 wave 3): `GoalFormState` reads 04's model through one `GoalFormModel(cal:locale:viewer:)`, which the view model builds from `storeClock`'s `cal` and `locale` and `store.unitsViewer` (the owner's units, as the Metrics editor's); the model's instance methods are called on it, and `goalKinds`, `reachAggs`, `defaultAgg`, `bindingId`, `nextCheckpoint`, `signature`, `targetSpan` and `durationWords` are statics on the type, as are its constants (`perDay`, `kindWords`, `options`, `checkpointNameMax`) | `GoalForm.swift` lines 272 to 283 at `8075ecc8` (`GoalFormTests` builds `GoalFormModel(cal: london, locale: en, viewer: metric)`); 04 §3.5; 00 §3.8, C-31, C-122; the build's final report, item 25 |
| §10.6 | Update (2026-12-18, K2.2 wave 3): the `GoalFormViewModel` bullet says `GoalFormState` (§13) holds the form's reducer and the `GoalFields.jsx` helpers the section names (`startGoal`, `startOn`, `readsAs`, `TIME_HOURS`, `MOVING_HOURS`, `measuredStepper`, `fmt`, `nudges`), none of them in 04's `GoalForm.swift`; checked and unchanged: §13's bullet and §13.1's rows already place them in TrackerKit's `Util/Goals/GoalFormState.swift` (owner 12, 00 §4.1), not the app target | `GoalForm.swift` header ("NOT HERE", lines 33 to 36) at `8075ecc8`; 04 §2.9; 00 §4.1; the build's final report, "Left out on purpose" item 7 |
| §13 | Critic (2026-12-18, wave 3 fold): the `GoalFormState` bullet and its Update row list every public static of `GoalFormModel`: the functions `goalKinds`, `reachAggs`, `defaultAgg` (the JS's `goalKindsFor`, `reachAggFor` and `defaultAgg`, which `GoalFields.jsx` line 398 and `useGoalForm.js` lines 96 to 97 read at `7ad3c23`), `bindingId`, `nextCheckpoint`, `signature`, `targetSpan` and `durationWords`, and the constants `perDay`, `kindWords`, `options` and `checkpointNameMax`, where three of the functions read as the whole list | `GoalForm.swift` lines 289, 292, 301, 322, 333, 340, 350, 485, 870, 1070, 1079 and 1115 at `8075ecc8` (`public static`; `checkpointNameBytes` line 324 is internal); 04 §3.5's `GoalFormModel` block; the wave 3 fold critic's cA-6 |

### For 00 and the README

- **New Swift files** (00 §4.3, app target, owner 12):
  `Tracker/Screens/Tracker/GoalPlanView.swift` (§7.14) in the
  `Tracker/Screens/Tracker/` row, and
  `Tracker/Screens/TrackerSettings/GoalPlanFields.swift` (§10.6, "The
  plan") in the `Tracker/Screens/TrackerSettings/` row. No new TrackerKit
  file: the plan's pure helpers (`timeHours`, `countUnit`, `planLook`,
  `currentFigure`, `checkpointNameExample`) go in 12's own
  `Util/Goals/GoalFormState.swift` (00 §4.1), and their vectors (§10.6)
  in the existing suite `GoalFormStateTests`. The page models are 05's
  (`TrackerPage`, `BoardTiles`, `TrackerForm`) and the plan's rules 04's
  (`GoalPace`, `GoalFormModel`), in their suites.
- **C-200 and C-203** (for the reconcile stage to extend): C-200's list
  gains P9.2's page parts (the head's `Since` label, mark and pace note,
  Pace and Checkpoints with Start again and Add, the pace on rows, tiles
  and the inspector; 12 §2.5, §4.4, §4.6, §7.6, §7.14) and C-203's the
  Goal section's plan (Counts, By when, Checkpoints; 12 §10.6) and the
  checkpoint blockers (§10.11, §11.5); the visual reference for both is
  the harness's `--variant pace` (`detail:Books`, `detail:Sketchbook`,
  `detail:Films`, `settings:Books/goal`, `detail:Run`:
  `tracker-books-pace`, `tracker-sketchbook-pace`, `tracker-films-pace`,
  `tracker-books-edit-goal-pace`, `tracker-run-pace`, Run's weekly total
  drawing no pace, check-preview-social.mjs line 2152),
  never run with `--variant library`.
- **Markers**: none.
- **Build plan**: no new item. A5.8 gains the head's mark and pace note,
  Pace and Checkpoints with Start again and Add (12 §7.6, §7.14) and the
  pace on rows and tiles (§2.5, §4.4); A5.9 the Goal section's plan
  fields (§10.6) and Save's checkpoint blocker (§10.11); A5.10 the goal
  step's blocker (§11.5). All three come after K2.2's wave 3 (04's
  `GoalPace`, `GoalForm`, `GoalText`) and 05's page parts.
- **Other specs must carry**: 10, `ProgressBar(mark:)` and `SolidHero`'s
  `progress.mark` (the bar's tick, past its edges);
  11 (and 00 §3), `RouteHints.addCheckpoint`, a one-shot seed keyed by
  the tracker's URI, set by the page's Add and by a universal link
  `…/edit/goal?add=checkpoint`; 04 §3.12,
  the Swift names this file reads: `GoalPace.maxCheckpoints`, `dayText`,
  `mapGoalFigures`, `checkpointProblemCount`, `buildsOverTime`,
  `checkpointRow`, `paceShort`, `startAgainGoal`; 05,
  `TrackerForm.checkpointBlocker`, `rescaleGoal` and the `TrackerPage`
  pace exports.
- **#176 (P10 and the scroll edges): no new Swift file for 12.** The
  library's views are 14's (`Tracker/Screens/Tracker/Library/`, 14 §3.1,
  names.md), placed by 12 in §7.3, §7.2's iPad rail, §10.9 and §11.4;
  its models are 14's `Util/Trackers/Library.swift`. The scroll edges are
  10's `.scrollFoot` and `.scrollEdges` (10 §6.5), placed in §7.2, §8.4,
  §10.3 and §11.2.
- **C-200 and C-203** (for the reconcile stage to extend, after the P9.2
  item above): C-200's list gains P10's page parts (a library's row,
  tile, one tap, head, `Kept in`, shelf or diary and foot; 12 §2.5, §4.4,
  §4.6, §7.3, §7.4, §7.6) and C-203's New tracker's `Books` and `Films`
  with `LibraryDraftFields` and settings' `LibrarySectionView` (§10.9,
  §11.3, §11.4); their reference is `--variant library` (`detail:Books`,
  `detail:Films`, `settings:Books`: `tracker-books-library`,
  `tracker-films-library`; scripts/preview/README.md line 1648), never
  run with `--variant pace`.
- **C-204** needs no text change; `nameExample` gains a library's name
  between a source's and a sport's (§10.4).
- **00 §3.14** `FlowRoute.newTracker(step:kind:startIn:)`: the route
  parser reads `?kind=auto|books|films` into 05's `KindID` `.auto`,
  `.books` or `.films` and ignores any other kind (§11.1); 05's `KindID`
  carries `.books` and `.films`.
- **Markers**: none for #176 either. The three not-settled points are
  §12.4's open lines, the port following the web.
- **Build plan**: no new item. A5.8 gains a library's head, foot, `Kept
  in` row and `LibraryPartsView` slot (12 §7) and its row, tile and one
  tap (§2.5, §4.4); A5.9 settings' `LibrarySectionView` slot and the
  check-in and lock-line rules (§10.5, §10.7, §10.9); A5.10 New tracker's
  `Books` and `Films` (§11.3 to §11.7). Each comes after 14's model
  (`Library`) and before 14's views are filled in; the phone foot, the
  Save bar and New tracker's foot need 10's `ScrollFoot` first.
- **Other specs must carry** (#176): 10, that the iPad New tracker foot
  and the settings Save bar take `background: Palette.canvas` (the web's
  `--canvas` from 1000px), so its "`Palette.page` for every foot" note
  holds only on a phone, and that its caller list names 12 §7.2, §8.4,
  §10.3 and §11.2; 11 (and 00 §3),
  `OverlayCenter.openLibrarySheet(_:uri:film:)` and the `.library`
  overlay kind, needing an account; 14,
  `LibraryPartsView(tracker:headingLevel:)` (default 2) and
  `LibrarySectionView(tracker:online:bare:)` as 12 calls them, and §11's
  line for the hand-built connection; 05, `TrackerForm`'s twelve `KINDS`,
  `logsItself`, `inputWords`, `createBlocker` and `previewModel` for a
  library, and `Connections.KNOWN_SOURCES`' two; 02, `copyTracker`
  re-stamping `connectedAt` and dropping `backfilledAt` on a library's
  copy too (§9.3).
- **The reconcile (r12): 00 §4.1.** The `Util/Goals/GoalFormState.swift`
  row (owner 12) gains the Goal section's stepper helpers, which 04 §2.9
  leaves to this file: `fmt`, `nudges`, `measuredStepper` (also read by
  the Metrics editor), `startGoal`, `startOn`, `readsAs` and
  `MOVING_HOURS`, beside `timeHours`, `countUnit`, `planLook`,
  `currentFigure` and `checkpointNameExample` (§13). No new Swift file,
  suite, ruling or owner question; markers: none.
- **The reconcile (r12): build plan.** A5.8's Pace and Checkpoints
  (`GoalPlanView`, §7.14) also read 04's `ProjectModel.goalPartsHold`
  (04 §4 step 11, wave 4), so they come after K2.4a (04's wave 4) as
  well as K2.2's wave 3. 04's placing of `CheckinFlow` (04 §4 row 20, wave 4) changes
  nothing here: the settings preview's `cardStart` reads
  `CheckinFlow.amountStart`, which K2 builds before any A5 step.
- **The reconcile (r12): other specs must carry.** 05 §2.3.3 (its last
  sentences) and its "#176, what other specs must carry" bullet: New
  tracker's who step offers no `A private space` for Books or Films
  (`useCreateTracker.js` makes `spaces` null for a library, and a space
  chosen before reads as the account default), so `createBlocker`'s
  `Books and films can’t go in a private space` is a backstop New tracker
  never reaches (12 §11.5), not what refuses the choice.
- **The reconcile (f12).** No new Swift file, suite, ruling, owner
  question or build-plan item; markers: none. This file now calls the
  names 00 and the other specs already fix: 00 §5's rename table's
  `OneTap.action(for:entries:running:now:cal:)` (§2.5, §13), 11 §1.2's
  mover `openTrackerSettings(_:section:addCheckpoint:)` with 00 §3.14's
  `RouteHints.addCheckpoint` (§1.2, §7.14, §10.1), 05 §2.5.1's
  `TrackerPage.goalRowWords(_:now:cal:locale:viewer:)` (§7.3.2, §9.3),
  04 §3.8's `ProjectModel` and `DatasetSchema.isValidExpr(_:fieldKeys:)`
  (§8.3, §10.5.3) and 10 §9.7's foot `Close` rule (§7.13, §8.2, §8.4).
  Other specs must carry: nothing (04 §2.8.3 already says the rollup
  editor shows its own sentence, and 10 §9.7 already names the import
  sheet, the match sheet and the photo viewer).
- **The critic (x12).** No new Swift file, suite, ruling, owner
  question or build-plan item; markers: none. 00 C-200's `--variant
  pace` list and §12.3 item 14 both name `tracker-run-pace`; the mover
  this file calls is 11 §1.2's and 00 §3.14's
  `openLibrarySheet(_:uri:film:)`, and the New tracker predicate 00 §5's
  `TrackerForm.logsItself(kind:)`. Other specs must carry: nothing.
- **K2.2 wave 3 (f12).** No new Swift file, suite, ruling, owner
  question or build-plan item; markers: none. This file now states 04's
  `GoalFormModel.checkpointIssues(_:_:now:)` as built (no `detail:`;
  `[GoalPace.CheckpointIssue]`, `issue` and `prior`; §10.6 "The plan"
  item 3, §13), `resolveBinding` and `bindingOptions` with `tracker:` or
  `subject:` (§13), `GoalFormState`'s one `GoalFormModel(cal:locale:viewer:)`
  (§13) and, in §10.6, that the `GoalFields.jsx` helpers and the reducer
  are `GoalFormState`'s (00 §4.1's row already names them). Other specs
  must carry: nothing (04 §3.5 already shows the signatures as built).

### Merge (2026-12-18: main d56a583, #179's GPX scanner)

Main moved from `7ad3c23` to `d56a583` with #179: `routeParse.js`'s GPX
tokenizer became a linear scanner (with a TEST-ONLY `gpxTokensForTest`),
`check-routes.mjs` gained two groups, and `data-map.md` §4.10's routes row
names the new export; 09 alone cites those parts (00's Web baseline). None
of this spec's web files changed, so nothing in it changes but the front
matter, which now names main (`git diff 7ad3c23e d56a5833`).

## Update log (2026-12-25: as built)

Built (README A5.6 to A5.10, A5.13a, A5.16, K2.9). Corrected in place: §1.2, §3.5,
§7.3, §8.3's steps, §8's scorecard fields, §10.11. The rest, where this spec
and the files differ:

| Section | As built |
|---|---|
| §1.1 | `RemoteTrackerViewModel` and `RemoteEntriesReader` are TrackerKit's (`Store/Social/`), as every other social page's model is |
| §1.3 | a link followed before the scene was read goes over the list or board the scene kept (`AppRouter.putBack(_:)`); a search typed for you by Siri stays |
| §2.5, §3 | `rowReading` and `tileModel` take `device:` (05's log) |
| §3.4 | the count an area's head reads ("7 trackers") leaves out the private trackers set aside; only Delete's question counts them |
| §7.13 | the import sheet is always at its full height on a phone |
| §9.1 | an address that names no record says the tracker is gone (the web's page loads for ever); a copy the store refuses says "Couldn’t copy that tracker. Try again." |
| §10.1 | one settings model a tracker, held weakly by address in the router |
| §10 | a date stops growing at the third accessibility size, where the system's compact picker is as wide as the page; a date and its clear button, a card's heading and Remove, and a pair of fields then stand one over the other |
| §10 | exports go through the share sheet, and the file is made when it is asked for |
| §13 | `startGoal`, `startOn`, `readsAs` and `currentFigure` are in `GoalCards`; `ChartDraft` is `ChartSheetState`; the page parts not named here are listed at 00 §4's "As built" |

Small headings are Gabarito (C-245). `contextMenu(preview:)` gets none of the
app's environment, so a preview is handed what it draws with.

## Update log (2026-12-26: the web's faults, mended in both)

`../web-faults.md` §2 has each. Here: §7.3, §7.5, §7.14, §8.6 to §9.2, §10.5 to §10.10
(a rating column's range, a Save over a changed record, C-255), §10.9 (quick
picks and bounds move with the precision; a hand-built connection, C-256), and
§11.7's toast. The second round: the unit beside a 1 in the goal's and a
target's steppers (§10.6), and a figure typed as the viewer's locale writes it
(04 §2.12.1). The log rows above quote the older words.

## Update log (2026-12-26: the web's last round)

`../web-faults.md` §2; 00 C-274. Here: every figure on these screens is in the
reader's signs, a field being typed in holds a plain one; a round's words
(§8.4's `RoundForm`), the import's privacy line (`importPrivacyNote(_:viewer:)`),
and a tracker's page and an area's, gone back past once it is deleted (00
C-270, the web too now).

## Update log (2026-12-26: Apple Health's past)

`26-health-history.md` (00 C-276 to C-279). Here: where past workouts come in
(§7.13), the Apple Health section's row and actions (§10.1), and the link sheet's
step before Create (§11.7).

## Update log (2026-12-29: rows that do one thing)

§8.3, §8.4, §10.5.1, §10.5.4, §3.5. A step's and a category's field had two arrows
and a menu or a close button beside it, so a name had half the row. Each has one
control now, and `Change the order` is a mode of its own, as on Check-ins. A match's
`Change` and `Discard` are in three dots; `Add trackers and challenges` and `Add a step
linked to a tracker` are outlined. The web changed the same way at the same time.
Suites: `RowOrderTests`, `CategoryListEditorTests`, `ProjectStepsTests`, and in the
simulator `TrackerPartsUITests` and `TrackerSettingsTests`.

## Update log (2026-12-31: teal.fm's plays, in both collections)

§10.9. The picker names teal.fm's plays under both of their collections:
`fm.teal.feed.play` first, then the older `fm.teal.alpha.feed.play` with the
line `Each song you play, in the older collection`. Both take the play icon and
the `artists.artistName` placeholder (it was `artistName`, which no play
carries: web-faults AW, mended the same day). A connection stored with that
old field opens in the editor on `artists.artistName`, and its summary's
`Reads` row says the same, both from 05's `editableConnection` and
`summaryRows`: no change to a screen. 05's update logs of the same day have
the rest.
Suites: `ConnectionTests`, `ConnectionFormTests`, `ConnectionWordsTests`,
`SourcePickerStateTests`.

## Update log (2027-01-01: suggested from the account's other apps)

§10.9: From your other apps over the sources in New tracker (00 C-314), and a
tracker that started with some of its past says from which day. Written on Linux:
parsed, not built or run.

## Update log (2027-01-01: Trackers grouped by area)

Web D-53 (plan Phase 28; 00 C-320). §1 (the file list's `GroupSelect`),
§1.2 (the two Trackers rows: by area unless `?group=checkin`), §1.3 (the
switch carries `?group=checkin`; "By area first"), §1.6 (what the shell
starts over with) and §2.2 (the select's order, on a phone and from 1000 pt)
were brought in line. The expected values are the web's, through
`Fixtures/trackers-grouping.json`. Written on Linux: TrackerKit's tests ran,
the app and its tests were only parsed.
