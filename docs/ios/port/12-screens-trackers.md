# 12 · Port spec: Trackers, a tracker's page, its settings, New tracker and boards

Scope of this file (the "trackers" slice of the native port):

| Web source | What it is | iOS home |
|---|---|---|
| `src/screens/trackers/*` | Trackers list (D4), board (D5, DD3), folders, the List / Board switch, the board inspector | `ios/Tracker/Screens/Trackers/` |
| `src/screens/boards/*` | custom boards (dashboards, D-4): the board picker, New board, Rename, Delete, charts on a board, Arrange, the chart sheet | `ios/Tracker/Screens/Boards/` |
| `src/screens/tracker/*.jsx` | a tracker's page (D6), its body (shared with the inspector), the foot, history, photos, its loading shape (`TrackerSkeleton`), someone else's tracker, and the public page a visitor reads signed out (D-22) | `ios/Tracker/Screens/Tracker/` |
| `src/screens/shared/MissingRecord.jsx`, `LoadNotice.jsx` | one of your records that isn't here (failed, offline, gone, refused) with Try again; the line for a load that failed over what a screen still shows | `ios/Tracker/Screens/Shared/` |
| `src/screens/tracker/time/*` | a timer's page parts: the running clock, double stops, the week by category, today's sessions, the foot | `ios/Tracker/Screens/Tracker/Time/` |
| `src/screens/tracker/journal/*` | a list tracker's journal, the photo viewer, the delete-with-photos question | `ios/Tracker/Screens/Tracker/Journal/` |
| `src/screens/tracker/project/*` | a project's steps, the steps editor, linking a step to a tracker | `ios/Tracker/Screens/Tracker/Project/` |
| `src/screens/tracker/game/*` | a game's match in play, scorecard, cricket board, record, head to head, the match sheet | `ios/Tracker/Screens/Tracker/Game/` |
| `src/screens/tracker/TrackerSettings.jsx`, `settings/*` | a tracker's settings (every section) and the shared field rows | `ios/Tracker/Screens/TrackerSettings/` |
| `src/screens/create/*` | New tracker: four steps (D7 to D10, DD4) or one page, and the live preview | `ios/Tracker/Screens/Create/` |
| `src/ui/charts/*` | the chart primitives (screen-level contract only; the primitive spec is `10-design-system.md` §9.8) | `ios/Tracker/DesignSystem/Charts/` |
| hooks | `useTrackersView`, `useTrackerGroups`, `useOneTap`, `useTrackerClock`, `useArmedClock`, `useMinute`, `useDashboardBoard`, `useTrackerDraft`, `useCreateTracker`, `useTrackerSettings`, `useTrackerSettingsPreview`, `useTrackerSettingsReveal`, `useGoalForm`, `useConnectionForm`, `useConnectionEditor`, `useProjectSteps`, `useGameMatch`, `useCricketTurn`, `useJournalPhotos` (`usePhotoUrl`), `useImageDrafts`, `useTimeCategoryFit`, `useStableRowIds`, `useRemoteRecord`, `useSpaceRecord`, `useRecordUri` (`useRecordUriState`), `useOwnRecords`, `useSignedOut`, `useWakeLock` | view models in the app target; every pure rule in TrackerKit (§13) |

Read with: `docs/design/spec.md` (binding: §2, §4, §5 Tile/TrackerRow/
Inspector, §6 the Trackers and New tracker rows, §7 copy, §8, §10),
`docs/design/data-map.md` (§1.4 tracker shape, §2.2 to §2.13, §2.19 to §2.21,
§5.7 the signed-out public pages, §6.5 to §6.8), `docs/design/decisions.md`
(D-4 boards, D-6 default visibility, D-8 the not-encrypted sentence, D-13
folders, D-15 the check-in is optional, D-20 copies, D-22 public pages; 00 §8
I-3), the artboards D4, D4b, D5, D6, D7, D8, D9, D10,
DD3, DD3-phone, DD4, DD4-phone (`docs/design/artboards/png/`), and the two
sibling port files: `10-design-system.md` (every primitive named below:
`TrackerRow`, `Tile`, `Board`, `InspectorPanel`, `SolidHero`, `SectionBlock`,
`ListRow`, `ConceptDisclosure`, `SelectMenu`, `Segmented`, `ChoiceCard`,
`Swatches`, `ConceptField`, `ConceptTextArea`, `ConceptStepper`, `PickGroup`,
`ChipRadioGroup`, `PrivacyNote`, `EmptyState`, `SheetScaffold`, `MoreMenu`,
the charts) and `11-screens-home-checkin.md` (the shell, `AppRouter`,
`OverlayCenter.openLogSheet`, the log sheet, toasts, `TrackerGlyph`, the
running clock strip).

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
  offline-first unless marked NET. `createTracker`, `copyTracker`,
  `createFolder` and `createDashboard` return `RepoRecord?` (nil with no
  account, 02 §3.4): a caller unwraps the result and, on nil, does nothing
  more (no toast, no navigation), as the web's `if (copy)`.
- A11y: the web's ARIA translated per file 10 §8.1 (`aria-current` →
  `.isSelected`, `aria-pressed` → `.isToggle` + `.isSelected`, `role=status`
  → an `AccessibilityNotification.Announcement`, headings → `.isHeader`,
  `aria-disabled` buttons stay focusable and say why: keep them enabled for
  VoiceOver with `.accessibilityHint` and make the action a no-op, never
  `.disabled(true)` where the web uses `aria-disabled`).
- Every screen works at Dynamic Type up to AX5 (rows stack past
  `.accessibility1`; `ViewThatFits` for the foot), in light and dark, and
  with Reduce Motion.
- Every "toast" below is `ToastCenter.push(message, tone:, ttl:, action:)`
  (file 11 §2.10); `ttl` in seconds; an `action` is `ToastAction(label:
  "Undo", run:)`.

**Contents**

1. Native architecture for this slice (files, routes, state, deep links)
2. Trackers, the list (D4)
3. Folders on the list (D-13)
4. Trackers, the board (D5, DD3) and the iPad inspector
5. Custom boards and their charts (D-4, P6.8)
6. The chart primitives at screen level (`src/ui/charts`)
7. A tracker's page (D6): head, body, foot, history, states, the shared state views
8. The substrates' page parts: time, list (journal), project, game, dataset, number
9. Someone else's tracker (read only, Track this too) and the signed-out public page
10. A tracker's settings (every section and row)
11. New tracker (D7 to D10, DD4, one page) and the live preview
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
    TrackersStateViews.swift      ListStateView: loading, error, empty, all archived, no match (§2.7)
    GroupSelect.swift             "Grouped by check-in ⌄" / "Group by Check-in ⌄"
    FolderSheet.swift             New folder / Edit {name} (§3)
    FolderMenu.swift              the ⋯ on a folder heading + DeleteFolderSheet
    BoardView.swift               the default board ("Your trackers") and BoardPending, a linked
                                  board not here yet (§4, §5.1)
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
  Tracker/
    TrackerRouteView.swift        resolves uri + suffix: Public (signed out) / Waiting / Unresolved /
                                  Missing / Remote / History / Page (§7.1)
    TrackerSkeleton.swift         the page's own loading shape (yours, or someone else's) (§7.1)
    TrackerPageView.swift         SolidHero + SolidPanel + body + foot (§7.2)
    TrackerBodyView.swift         the shared body (page and inspector, `compact`) (§7.3)
    TrackerFigure.swift           the inspector's figure (DD3)
    MonthSection.swift            MonthGrid + month navigation
    AboutRows.swift               Asked in · Goal · Finish by · Counts · Who can see it
    TrackerFootView.swift         main action + quick pick, or the reason (§7.4)
    HistorySection.swift          History / Recent / See all; HistoryList; FullHistoryView (§7.5)
    EntryImagesView.swift         photo thumbnails with alt text standing in
    RemoteTrackerView.swift       someone else's tracker, and every tracker signed out (§9)
    OwnSpaceRecordView.swift      one of yours at a space link this session doesn't read, + OwnSpaceStateViewModel (§7.1)
    Time/       TimeTopView.swift (RunningHere, elsewhere line), TimeConflicts.swift,
                ReconcileCard.swift, TimePartsView.swift, TimeFootView.swift
    Journal/    JournalView.swift, JournalEntryRow.swift, PhotoViewerSheet.swift,
                DeletePhotosSheet.swift
    Project/    ProjectStepsView.swift, StepEditRow.swift, AddStepField.swift, LinkStepSheet.swift
    Game/       GameTopView.swift, GamePartsView.swift, GameFootView.swift (+ WhoSheet, EndSheet),
                ScorecardView.swift (Totals, RoundsTable, RoundForm, RoundSheet),
                CricketBoardView.swift, MatchSheet.swift
  TrackerSettings/
    TrackerSettingsView.swift     route, states, sections, Save bar, leave guards (§10)
    SettingsSections.swift        DetailsSection, InputSection, GoalSection, CheckinsSection
    DetailsFields.swift  InputFields.swift  GoalFields.swift  WhoFields.swift
    SharingSection.swift  ConnectionSection.swift  ConnectionFields.swift  MoreSection.swift
    CategoryEditor.swift  WordsEditor.swift  PicksEditor.swift  StepsEditor.swift
    FieldsEditor.swift  GameEditor.swift
  Create/
    NewTrackerFlow.swift          the flow container (FocusScreen), steps, one page (§11)
    KindStepView.swift  DetailsStepView.swift  GoalStepView.swift  WhoStepView.swift
    OnePageView.swift   CreateStepList.swift (iPad left column)
    TrackerPreview.swift          "How it will look" (check-in card, list row, board tile)
  Shared/                         (beside 11's TrackerGlyphView and NotFoundView)
    MissingRecordView.swift       one of yours that isn't here: failed, offline, gone, refused, unread (§7.10)
    HeldLines.swift               HeldRowNote (a held tracker's few words in a row) and ClosedLockLine (§2.5, §7.4)
    LoadNoticeView.swift          the line for a load that failed over what is shown (§7.10)
    TryAgainButton.swift          Try again, busy until the load answers (§7.10)
    MadeToasts.swift              the "made" toast id per new tracker URI, this launch only (§7.10)
```

View models (app target, `@MainActor @Observable`, one per screen, thin
wrappers that read `TrackerStore` and call TrackerKit's pure models):
`TrackersListModel`, `BoardModel`, `DashboardModel`, `ChartDraftModel`,
`TrackerPageModel`, `TimeTrackerModel`, `JournalModel`, `ProjectStepsModel`
(port of `useProjectSteps`), `GameMatchModel` (port of `useGameMatch`),
`CricketTurnModel` (`useCricketTurn`), `TrackerSettingsModel`
(`useTrackerSettings`), `ConnectionEditorModel` (`useConnectionEditor`),
`ConnectionFormModel` (`useConnectionForm`), `GoalFormModel`
(`useGoalForm`), `TrackerDraftModel` (`useTrackerDraft` +
`useCreateTracker`), `PreviewModel` (`useTrackerSettingsPreview`).

### 1.2 Routes this slice adds to `AppRoute`

File 11 §1.2 defines `AppRoute`; this file uses and adds:

| Web path | `AppRoute` / `FlowRoute` | Notes |
|---|---|---|
| `/trackers`, `/trackers?group=folder` | the Trackers tab root, `TrackersViewState(view: .list, group:)` | `?group=folder` sets `group = .folder` |
| `/trackers/board`, `?board=<rkey>`, `?group=folder` | the Trackers tab root with `view: .board`, `boardKey`, `group` | `/insights`, `/insights/*` redirect here; `/folder/*` to `/trackers` (`routes.jsx`) |
| `/profile/:actor/:nsid/:rkey` and `/space/:authority/:type/:skey/:did/:nsid/:rkey` | `.tracker(uri:, suffix: nil)` | a tracker's page, yours or someone else's (§7.1) |
| `…/history` | `.tracker(uri:, suffix: .history)` | the whole history |
| `…/log` | `.tracker(uri:, suffix: .log)` | the page with the log sheet opened once; the route then becomes the page's (replace) |
| `…/edit`, `…/edit/:section` | `.trackerSettings(uri:, section:)` | sections `details`, `input`, `goal`, `checkins`, `sharing`, `connection`, `more` |
| `/trackers/new`, `/trackers/new/details`, `/goal`, `/who`, `/all` | `FlowRoute.newTracker(step:)` | `step: .kind, .details, .goal, .who, .all` |

Signed out (00 §8 I-3, D-22) a tracker's permalink and its `…/history` are
public pages (`RouteParser.publicPageOf`), drawn read only inside file 11
§2.15's `PublicShell` (§9.4). Every other route in this table (the list, the
board and `?board=`, `…/log`, `…/edit`, New tracker, the `/space/…` form)
shows the sign-in at that address, which returns there after signing in.

Movers (keep the web names): `openTrackers()`, `openBoard()`,
`openCreate()`, `openTracker(uri, suffix:)`, `openTrackerSettings(uri,
section:)`. A deep link builds the full stack: `[.tracker(uri)]` under the
Trackers tab for a settings link (`[.tracker(uri), .trackerSettings(uri,
section)]`), so the system back button leads to the page, then to Trackers
(the web's `useBack(trackerPath(uri), name)`).

### 1.3 The List | Board switch is state, not a push

On the web List and Board are two routes with a `nav` segmented control
whose focus is carried across the remount (`ViewSwitch.jsx`'s armed focus).
Natively they are one screen, `TrackersScreen`, whose content switches on
`TrackersViewState.view` with no navigation push, so:

- the switch keeps focus by itself (no armed-focus workaround);
- `group` and `query` are shared by both views, exactly as the web carries
  `?group=folder` across the switch (`useTrackersView().search`);
- persist `view`, `group` and `boardKey` with `@SceneStorage` (keys
  `trackers.view`, `trackers.group`, `trackers.board`) so a relaunch returns
  to the same view (the web keeps them in the URL; this is the native
  equivalent of a reload);
- the query is **not** persisted (the web's is `useState`, reset on leaving).

A deep link to `/trackers/board?board=<rkey>` sets `view = .board`,
`boardKey = rkey`; `/trackers?group=folder` sets `view = .list`,
`group = .folder`.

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

---

## 2. Trackers, the list (D4; `Trackers.jsx`, `TrackerListRow.jsx`, `TrackersTop.jsx`, `ViewSwitch.jsx`, `useTrackersView.js`)

### 2.1 Entry and purpose

The Trackers tab root (`/trackers`). The direct way to use the app (D-15):
every tracker grouped by the check-in that asks for it, each row with its
reading and its one-tap action; the row opens the tracker's page. Search
matches names and descriptions; archived trackers wait folded at the foot.
Grouped by folder, it is also where folders are made and changed (§3).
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
4. **Tools row**: left, the count (13/18 at 600 `dim`, an announced status):
   `{n} tracker` / `{n} trackers`, or while searching `{n} match` /
   `{n} matches` (the count of matching trackers plus matching archived
   ones). Right: the group select, `SelectMenu(look: .bare, size: .sm,
   label: "Group trackers")` with options `Grouped by check-in` and
   `Grouped by folder`.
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
   - With **no check-ins at all**, one group with no heading
     (accessibility label `Your trackers`).
   - Grouped by **folder**: each folder's heading is its name with meta
     `{n} tracker(s)` and a `MoreMenu` at the heading's end (§3); an empty
     folder keeps its place with meta `Empty` and a line `Nothing in it
     yet.` or `Its trackers are archived.`; trackers in no folder come last
     under `In no folder` (no heading at all when there are no folders); a
     tracker in two folders shows in both.
   - Grouped by folder on a phone, a text button `+ New folder` sits at the
     list's end (not while searching).
6. **Archived** (only when there are archived trackers matching the query):
   a `ConceptDisclosure` titled `Archived`, meta `{n} tracker(s)`, 24 pt
   above; open by default while searching, when every tracker is archived
   (§2.7), or when arriving from the board's "See it in the list" / "See
   them in the list" (`openArchived`). Rows are the archived trackers,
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
- Tools row: the count at the left; at the right, grouped by folder, a text
  button `+ New folder` first, then `SelectMenu(look: .outline, label:
  "Group by", lead: "Group by")` with options `Check-in` and `Folder`.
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
- `folderGroups(trackers, folders, withEmpty:)` as described in §2.2 step 5
  (group-space descriptor folders, i.e. folders in a space, are never
  shown).
- `filterGroups(groups, query)`: a tracker matches when its name plus
  description contains **every** word of the query (case-insensitive);
  empty groups drop. `countTrackers` counts each tracker once.
- `archivedTracks(trackers)` (most recently archived first) filtered by
  `matchesQuery`.

### 2.5 A row (`TrackerListRow` → `TrackerRow`)

`TrackerRow(color: colorIdOf(tracker) (= labelOf(tracker) ?? "grey"),
icon: TrackerGlyph, name: name ?? "Untitled", subtitle: rowReading(…),
target: .open(tracker), action:)`. Note the two name fallbacks: the row
(and its `sheet` labels) say `Untitled`, while `oneTapFor`'s own
accessibility labels (`toggle`, `step`, `start`, `stop`, `open`) fall back
to `this tracker`.

**The reading** (`boardTiles.rowReading(tracker, entries, now:, ctx:,
running:, liveSeconds:, group:, noted:)`, TrackerKit `RowReading`): a figure
with its unit and scope, then ` · automatic` when connected, then ` · off
your profile`, or in a space where it is (`SpacesView.spaceRowWord(tracker,
group)`, `group` the spaces store's row for its space): ` · your private
space`, ` · private group`, or ` · open to anyone` for a hosted group its
admins opened (a group is never called a space); an archived tracker reads
only `Archived {short date}`. A connected tracker whose last forward sync
couldn't count (`store.connectionNote(for: uri)` `uncounted` or `undated`, §10.9)
reads `New ones aren’t being counted` in the figure's place (`noted.row`,
never a 0 read as fact). The figure by kind:

| Tracker | Reading |
|---|---|
| project | `{done} of {total} steps`, or `No steps yet` |
| time, running here | `Running · {1h 06m}` (ticks) |
| time | `{1h 06m} today`, else `{1h 06m} this week`, else `Nothing this week` |
| list | `Last {note|entry|pick} {today|yesterday|Thursday|12 Oct}`, else `No notes yet` / `No entries yet` / `Nothing picked yet` |
| dataset | `{n} of {t} session(s) this week` (weekly streak goal), else `{n} session(s) this week` |
| game | `{n} played this week` + ` · {w} won` when any |
| number · counter | `{n} of {target} {unit}` (a pace target), else `{n} {unit} today` |
| number · toggle | `{n}-day streak` / `{n}-week streak` (streak goal, n > 0), else `Done today`, else `{k} of {d} days this week`, else `Not done yet` |
| number · rating | `Not rated yet`, else `{word} · {n} today` (word from the rating labels) or `{n} today` |
| number · amount, reach goal | `{x} of {target} {unit} today` (latest, per day); `Nothing logged yet` (latest, nothing logged); else `{x} of {target} {unit}` (the engine's `current`) + ` on average` (+ ` {scope}`) for a mean, or ` {scope}` for a sum with a period, where `{scope}` is `scopeWords(goalScopeOf(goal))`: `today` / `this week` / `this month` (no tail for an all-time sum or a latest that is not per day) |
| number · counts another app's records | `{n} {post|posts} today` (unit singular for one) |
| number · amount, otherwise | `{71.4 kg} today` / `yesterday` / `{x} on {Thursday}`, else `Nothing logged yet` |

**Held rows** (one of yours in a space this session can't write, the store's
`held`; `SpacesView.heldRowOf(tracker)` and `closedLockOf(tracker)`, drawn by
00 §4.3's `HeldRowNote`):

- its group closed to you (a closed code: `not-member`,
  `closed-to-members`, `deleted`, `deactivated`, `unknown-host`,
  `app-refused`, `version`; only ever a group): the held words **in place
  of** the reading, `Its group isn’t open to you` (`not-member`,
  `closed-to-members`), `Its group was deleted`, `Its group is switched
  off`, else `Its group can’t be opened here`, and **no one-tap action**
  (its page says why);
- held until it can sync (any other code: the sign-in or the host doesn't
  cover it now, or the read failed for now, `unreachable`): the reading,
  then ` · may be out of date` (`May be out of date` with its first letter
  lowered), with its action as usual.

**The action** (`useOneTap` → TrackerKit `OneTap.oneTapFor(tracker,
entries, running)`, bound by `OneTapModel`): none for an archived or a
connected (auto-tracked) number tracker, nor for one whose group is closed
to you. Otherwise:

| `action` | Button | Accessibility label | Does |
|---|---|---|---|
| `toggle` | check icon, `kind: .toggle`, `pressed` = done today | `{name} done today`, one name whatever the state; done is `.isSelected` on the `.isToggle` button ("Stretch done today, toggle button, selected") | `store.tapToggle(t, entries)` (haptic `.success` on done, `.impact(.light)` on undo) |
| `step` | plus icon | `Add {step} to {name}` | `store.stepCounter(t, stepScaled)` (the only tap path; never reimplement with `logNumber`) |
| `start` | `▸ Start` (wide, play icon 12) | `Start the clock on {name}` | `ClockActions.start(t)` (stops and logs any other clock first, §1.4) |
| `stop` | `■ Stop` (wide, `kind: .solid`) | `Stop the clock on {name}` | `ClockActions.stop()` |
| `open` | `Open` | `Open {name}` | `openTracker(uri)` (games and projects) |
| `sheet` | `Pick` (choice list), `Note` (other lists), `Rate` (rating), else `Log` | `Pick one for {name}` / `Add a note to {name}` / `Rate {name}` / `Log {name}` | `OverlayCenter.openLogSheet(trackerUri:)` |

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
| Folder heading ⋯, New folder | §3 |
| Pull to refresh | `await store.refresh()` |

### 2.7 States (`ListState`)

Shown instead of the tools and groups (`total` counts live plus archived;
a failed load is never read as none, 05 §2.5.8):

- **First load failed, with nothing on this device and nothing made since**
  (`status == .error && total == 0`): `EmptyState(title: "Your trackers
  didn’t load", live)`; online: icon `.alert`, message `Check the connection
  and try again.` and `TryAgainButton()` (§7.10); offline: icon `.offline`,
  message `They load when you’re back online.` and no button.
- **Loading with nothing yet** (`status != .ready` and no trackers): a
  `Loading` container labelled `Loading your trackers` with four
  `SkeletonRow`s.
- **No trackers yet**: title `No trackers yet`, message `Make one from
  scratch, or start from a few ideas.`; on iPad the buttons `+ New tracker`
  (primary, `openCreate()`) and `Show me ideas` (secondary, replays first
  run: `OnboardingCenter.open()`, file 11 §9); on a phone only `Show me
  ideas`, since the header's `+ New` is the way to make one (one ink button
  a screen, spec §2.1).
- **Every tracker archived** (not searching, no live tracker, at least one
  archived): instead of the tools row and the groups, `EmptyState(title:
  "Your tracker is archived")` (one) / `"Every tracker is archived"`,
  message `Unarchive one to log it again, or make a new one.`, then the
  `Archived` disclosure, open.
- **Nothing matches the search** (query set, no live match and no archived
  match): title `No trackers match` (announced), message `Nothing called
  “{query}” in a name or description.`, button `Clear search`.

Over a list that shows, a `LoadNoticeView` (§7.10) sits between the header
and the tools row (20 pt above, 16 below) and says why the list may be
incomplete (`loadNotice`):

- the first load failed but trackers were made since (`status == .error`,
  `total > 0`): online `Your other trackers didn’t load.` with Try again;
  offline `Your other trackers load once you’re back online.` (offline icon,
  no button);
- this device's copy did not refresh (`status == .ready`, `settledAt != nil`,
  `loadedAt == nil`, online): `These may be out of date: [App name]
  couldn’t read them all.` with Try again;
- else nothing (the line takes no room and stays mounted, so new words are
  announced).

While the list or the board draws its own failed-load card or line
(`status == .error`), it holds 02 §3.8's `.loadErrorCard(active: true)`, so file
11's app-wide failed-load toast stands aside (one fact, one place).

Offline with data: the list works as normal (every one-tap is OFF); the sync
status (file 11 §2.6) says so in the header area.

### 2.8 Accessibility

- One `h1` (`Trackers`); group titles are `.isHeader` (h2); the count is
  announced when it changes during a search (debounced 500 ms, polite).
- A folded check-in is a header button with value Expanded/Collapsed.
- Rows: two elements each (§2.5). A toggle action is `.isToggle` with
  `.isSelected` when done. Haptics only where the store calls them
  (`tapToggle`, `stepCounter`).
- The search field is reachable as the first control after the title; with
  a hardware keyboard `/` focuses it (switchable off with the keyboard
  shortcuts setting, file 11 §2.12).

---

## 3. Folders on the list (D-13; `FolderTools.jsx`, `utils/boardGroups.js`)

Folders have no screen of their own: grouped by folder, the list makes and
changes them. A folder is a public record (`to.atpota.tracker.folder` in the
public repo), so only live trackers in the public repo are offered
(`folderPickList`); whatever else it holds (a challenge, an archived
tracker, one this device doesn't know) is kept on save
(`folderMembersToSave`). All writes are OFF.

### 3.1 `New folder` button

`Button(variant: .text, size: .sm, icon: .plus) "New folder"`: in the
tools row on iPad (before the group select), at the list's end on a phone.
Opens `FolderSheet(folder: nil)`.

### 3.2 `FolderSheet` (new or edit)

A sheet (`SheetScaffold`; centred form on iPad):

- Title: `New folder`, or `Edit {name}` (`Edit the folder` when nameless).
- Body (20 pt gaps):
  1. `ConceptField(label: "Name", placeholder: "Body", maxLength: 64)`,
     focused on open (`initialFocus`); pressing save with a blank name shows
     the field error `Give the folder a name` and focuses the field.
  2. With trackers to offer: a checkbox list, legend `Trackers in it`, one
     `Toggle(.checkbox)` row per tracker **sorted by name**; else the note
     `No trackers to put in it yet. Make one, then file it here or from its
     settings.`
  3. With two or more chosen: a section `The order they show in` (13/18 at
     700 `dim`, `.isHeader` h3), an ordered list of the chosen trackers in
     folder order, each row (min 52 pt): a 32 pt `RowIcon`, the name (16/22 at 700), and two
     bare 44 pt buttons `Move {name} up` / `Move {name} down` (chevrons; the
     first/last stays focusable but inert at its end). A move announces
     `{name} moved to {i} of {n}.` (polite) and keeps focus on the pressed
     button.
- Foot: `Cancel` (secondary; inert while saving) and the primary, `full`:
  `Make the folder` (new) / `Save` (edit), busy label `Saving`.
- Save: `members = folderMembersToSave(before, chosen, listed)`; new →
  `store.createFolder(name:, members:)`, toast `Made the {name} folder`
  (success, 2.5 s); edit → `store.updateFolder(folder, name:, members:)`,
  toast `Saved the {name} folder` (success, 2.5 s). Each opening starts from
  the folder as it is now (members filtered to the listed ones).
- Native: replace the Move up/down buttons with an `EditButton`-driven
  `List` in `.editMode(.active)` with `.onMove` **and** keep the two
  buttons as `accessibilityActions` ("Move up", "Move down") on each row, so
  VoiceOver and Switch Control users get the same one-step moves and the
  same announcement.

### 3.3 `FolderMenu` (⋯ on a folder heading) and delete

- `MoreMenu(label: "More for the {name} folder")` with `Edit folder` (edit
  icon) and, separated, `Delete folder` (close icon, `.destructive`).
- Edit opens `FolderSheet(folder:)`.
- Delete opens a confirm sheet: title `Delete the {name} folder?`,
  description `Its tracker stays, with everything logged. Only the folder
  goes.` (one tracker) / `Its {n} trackers stay, with everything logged.
  Only the folder goes.` / `Only the folder goes.` (empty); foot `Keep it`
  (secondary) and `Delete folder` (primary full, busy `Deleting`). On
  delete: `store.deleteFolder(folder)`, toast `Deleted the {name} folder.
  Its trackers are still here.` (info, 3.5 s); the heading went with it,
  so move VoiceOver focus to the screen title.
- Folder name fallback: `Folder`.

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
   check-in reads `Done at {07:12}`; no heading for the single unnamed
   group (label `Your trackers`). Under each, a `Board` grid (two columns,
   10 pt apart) of tiles (§4.4).
4. With **no custom boards yet**, `+ New board` sits at the end of the
   board instead of in the tools.
5. Grouped by folder, the board calls `useTrackerGroups(group)` **without**
   `withEmpty`: an empty folder is not drawn, and there is no folder `⋯`
   and no `New folder` here (folders are made and changed on the list, §3).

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
| `session` | `TileSession(when, rows)` | half (compact figure instead, below) | tile |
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
  this week, not archived, not connected, and never on a tracker whose group
  is closed to you (`closedLockOf`: its page says why).
- A connected tracker that isn't counting (`store.connectionNote(for: uri)`):
  `notedTile(model, noted)` takes its figure, unit, caption, chart, compact
  form and action away and makes `summary` and `note` `New ones aren’t being
  counted` (a week of zeros would read as fact).
- `linkLabel`: `"{name}. Show in the panel"` (iPad); on a phone none, so
  the link is named by the title alone (`Run`). The figures are the tile's
  own words and its chart's text, read once, never repeated in the link's
  name.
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
- game: value `{n}`, unit `played`, caption `Record {3–1}` (`recordLine`).
- number · counter: with a pace target this week, a `ring` labelled `{n}
  of {target} {unit} today`; else `bars`, value today's (`{n}`) with note
  `Today. {total} {unit} this week`.
- number · toggle: `boxes`; with a streak goal value `{n}` unit `day
  running` / `days running`; else value `{kept}` unit `of {n} day(s)`.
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
- number · measurement: `trend` of this month's readings, value the latest,
  meta `+{0.6 kg} this month` / `−{0.6 kg} this month` (a real minus sign)
  / `No change this month`; nothing yet: note `Nothing logged yet` (kind
  `text`).
- `summary` (the tile in one sentence; New tracker's and settings' preview
  sentence reads it as "On your board: …", §11.6; the board's tile link no
  longer does), e.g. `Run, 14.1 of 20 km
  this week, 5.9 km to go`, `Meditate, 13-day streak, 5 days done this
  week`, `Mood, average 3.3 this week, not rated today`.

### 4.5 States

- The same `ListState` as the list for error, loading and no trackers
  (§2.7, the phone's `No trackers yet` with only `Show me ideas`), the same
  `LoadNoticeView` over the board (not while a linked board is pending,
  §5.1), and the same `.loadErrorCard(active:)`.
- Searching with no match: `No trackers match` (as §2.7).
- **Only archived trackers** (not searching): title `Your tracker is
  archived` (one) / `Every tracker is archived`, message `Unarchive one to
  see it here.`; button `See it in the list` (one) / `See them in the list`
  (secondary) → switch to List with the Archived disclosure open
  (`openArchived = true`). The tools hold only the board picker (once you
  have a board): no week or group select, and no `+ New board` (in the tools
  or at the board's end), since there is nothing to group, show or chart.
- A custom board picked: §5.

### 4.6 The inspector (iPad; DD3 right)

`InspectorPanel` inside `.inspector(isPresented: $selection != nil)`:

- head: `RowIcon` (the label's solid with the glyph), title = the
  tracker's name (`Tracker`), `titleFocusable` (VoiceOver focus lands on it
  when it opens), actions: `Edit` (secondary `sm`, label `Edit {name}`) →
  `openTrackerSettings(uri)`; a close button (`Close panel`).
- body: `TrackerBodyView(tracker, compact: true, headingLevel: 3)` (§7.3:
  the figure, the month small, the about rows, `Recent`), then a text
  button `Open {name}’s page` → `openTracker(uri)`.
- foot (pinned): `TrackerFootView(size: .md)` (§7.4): DD3 "5 km" + "Log a
  run".
- Behaviour: selecting the selected tile again moves VoiceOver focus to the
  inspector title; a selection that disappears (deleted, archived,
  searched away) closes the panel; Esc closes it; closing returns VoiceOver
  focus to the tile that opened it (`@AccessibilityFocusState` keyed by
  tracker URI), else the screen title. Selection is cleared when a custom
  board is shown or the size class becomes compact.

### 4.7 Accessibility

Each tile is one element (button on iPad, link on phone) labelled by
`linkLabel` (iPad) or the tracker's name (phone), with its figures, note
and chart text as the element's value, and `.isSelected` when selected;
the counter's plus is a
separate element. Group headings are headers; each grid is a container
labelled by its heading. Charts carry their text alternatives (§6).

---

## 5. Custom boards and their charts (D-4, P6.8; `screens/boards/*`, `useDashboardBoard`, `utils/dashboard.js`)

### 5.1 Model

- `boards = liveBoards(store.dashboards)` (not archived, oldest first).
- `dashboard = boardForKey(boards, boardKey)`; a key that names no board
  falls back to the default board only once a whole load has come back
  without it (`TrackerPage.missingState` over the store's `status`,
  `loadedAt`, `settledAt` and `online` is `MissingState.gone`, 05 §2.5.8),
  so a cold link or a failed load never drops it.
  Until then `pending` is the reason and **BoardPending** shows in place of
  the board (no tools, no load notice):
  - `.wait`: `Loading` labelled `Loading the board` over a `Board` grid of
    four tile skeletons (radius `--r-card`, the tile skeleton's height), so
    nothing reflows when the tiles land;
  - `.offline`: `MissingRecordView(why: .offline, title: "This board isn’t
    on this device yet")` with `It needs a connection to load. It opens once
    you’re back online.`;
  - `.failed`: `MissingRecordView(why: .failed, title: "This board didn’t
    load")` (its own line and Try again, §7.10);
  - both with the action `Show your trackers` (secondary sm) → the default
    board (`boardKey = ""`).
- Writes (all OFF, public repo): `createDashboard(title:)` (stamps
  `visibility: "unlisted"`, `widgets: []`, prepends to `store.dashboards`),
  `updateDashboard(d, title:)`, `deleteDashboard(d)` (its widgets go too:
  every widget the board lists or that names it),
  `createWidget(dashboardUri, fields)` (appends the new widget's URI to the
  board's `widgets`; returns nil and toasts, tone `error`, `Trackers in
  {place} can’t be added to a dashboard yet.` (curly apostrophe) for a space
  tracker, `{place}` by where it is: `a private space` (your own),
  `a private group`, or `a private space or a private group` for a mix; 02
  owns the leak words), `updateWidget(w, fields)` (the **same** refusal and
  nil when `fields.tracker` names a space tracker; returns nothing on
  success),
  `deleteWidget(w)` (also drops it from the board's `widgets`),
  `reorderWidgets(d, uris)` (= `updateDashboard(d, widgets: uris)`).

### 5.2 Board controls (`BoardControls.jsx`, `BoardSheets.jsx`)

- **Board picker** (once a board exists): options `Your trackers`, then
  each board (`boardName`: its title, else `Untitled board`).
- **New board** (text button `+ New board`) → `BoardNameSheet(new)`.
- **The board's ⋯** (`MoreMenu(label: "More for {board}")`, only on a
  custom board): `Rename the board`; `Share to Bluesky` (only when
  `boardSharePayload` is non-nil: at least one public chart with a figure;
  opens the composer, file 11 §2.9); `New board`; separated, `Delete the
  board` (destructive). The payload is 06's static
  `ShareBoard.boardSharePayload(dashboard:widgets:trackers:entriesByTracker:session:now:cal:locale:links:)`
  called with the same `now`, calendar and locale the board's tiles were
  drawn with (no `Dashboard` instance), so the post says what the board
  showed.
- Opening any of these sheets first drops a pending chart Undo toast
  (`BoardUndo.drop()`).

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
  inert (dimmed, with the hint) and a press toasts `A board holds 100
  charts. Remove one to add another.` (info, 3.5 s) instead of opening the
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

- `linkLabel`: `{heading}. Open {tracker name}` (`Weekly distance. Open
  Run`) when the heading is not the tracker's name; else none (the title
  alone). The figures are left to the tile's words.
- A chart whose tracker was deleted: grey, no target, note `Its tracker was
  deleted. Edit the chart to pick another, or remove it.`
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
  of {d} days logged, the most {top} in a day` (the last clause only when
  something is logged and the busiest day's figure is not exactly 1),
  `Nothing logged yet`.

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

1. No chartable tracker (no other body; when adding, the foot holds only
   `Cancel`):
   when some archived tracker could be charted once unarchived
   (`archivedChartable(trackers) > 0`), `Every tracker is archived.
   Unarchive one to chart it.` (every tracker is archived) or `Your trackers
   that log a number, a time, a note or a row are archived. Unarchive one to
   chart it.`; else `No tracker can be charted yet. Make one that logs a
   number, a time, a note or a row, and chart it here.`
2. The live picture (group labelled `How the chart will look`): a
   `WidgetTileView(preview: true)` of the draft, when there is no refusal.
3. Editing a saved chart of a tracker that may be posted: `Share to
   Bluesky` (secondary sm, share icon) → closes the sheet, then opens the
   composer (`ShareBoard.chartSharePayload(widget:tracker:entries:session:now:cal:locale:links:)`,
   with the `now`, calendar and locale the tile was drawn with); while the draft differs from the saved
   chart it stays focusable but inert with the note `Save the chart first,
   then share it.` A chart whose tracker is off your profile instead shows
   `{name} is off your profile, so this chart isn’t shared to Bluesky.`
4. `Tracker`: `SelectMenu(look: .sunken)` of the trackers, a space one
   marked by where it is: `{name} (your private space)`, `{name} (private
   group)`, `{name} (open to anyone)` (`spaceRowWord`). Picking another tracker resets the draft to
   what fits it (`defaultDraft`), keeping a typed name.
5. A refusal (`chartRefusal`) replaces the rest: `{name} is archived.
   Unarchive it to chart it.`; `{name} is a project. Its steps show on its
   page, not in a chart.`; `{name} can't be charted yet.`; for a space
   tracker `{name} is in your private space. Charts of private trackers
   can’t go on a board yet.`, or in a group `{name} is in a private group.
   Charts of private trackers can’t go on a board yet.`, shown as a
   `PrivacyNote(kind: .space(notEncrypted:))`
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
   again.`, never the thrown message (spec §10.5).

Foot: editing: `Remove` (secondary, → §5.3 remove) and `Save` (primary
full, busy `Saving`); adding: `Cancel` and, when there is a tracker to
chart, `Add the chart` (busy `Adding`). Disabled with no tracker or a
refusal. Save: `draftFields(draft, tracker)`;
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
figure, the month, where it is asked and who can see it, the part that fits
what it tracks, its history (edit and delete any entry), and at the foot the
main action with a quick pick.

### 7.1 Entry and route resolution (`TrackerRouteView`)

Reached from a list row, a tile (phone), the inspector's `Open {name}’s
page`, Home, a feed card, a notification, a deep or universal link
(`/profile/:actor/:nsid/:rkey`, the `/space/…` form), the reconcile toast,
and the App Intents "Open tracker". `TrackerRouteView(uri: String?, suffix:
.none | .history | .log, focus: .none | .reconcile)` decides, in order
(`uri` is nil while a handle in the link resolves, or when it didn't:
`RecordURIState(uri, status: .ready | .resolving | .missing | .offline |
.failed, retry)`, the port of `useRecordUriState`; a `/space/…` link never
resolves anything):

| Condition | Shows |
|---|---|
| signed out (`auth.isReady && !auth.isAuthenticated`, the web's `useSignedOut`) | **Public**: every tracker, the owner's own included, is `RemoteTrackerView(uri, signedOut: true)` (§9.4), `…/history` the same page; the store is never asked (it never starts without an account) |
| `uri == nil`, the handle still resolving | **Waiting**: `TrackerSkeleton` (below), back to `Trackers` |
| `uri == nil`, no account has the handle (`.missing`) | **Unresolved**: sub-page titled `Tracker`; `MissingRecordView(why: .gone, title: "No account has that handle", live)` / `The link may be mistyped, or the handle may have changed.` with `All trackers` (secondary sm → Trackers) |
| `uri == nil`, offline | `MissingRecordView(why: .offline, title: "This tracker needs a connection")` / `It opens once you’re back online.` |
| `uri == nil`, the resolve didn't answer (`.failed`) | `MissingRecordView(why: .failed, title: "This tracker didn’t load", onRetry: resolve again)` (its own line, §7.10) |
| not in the store, not your repo (`isMine` false) | `RemoteTrackerView(uri)` (§9) |
| not in the store, yours, its put refused for good (`store.wasRefused(uri)`) | **Refused**: `MissingRecordView(why: .refused, title: "This tracker wasn’t saved")` / `The server refused it, so it isn’t in your account. Make it again.` with `New tracker` (secondary sm → `openCreate()`); the view applies `.claimRefused(uri, active: true)` (02 §3.4), so the dropped-write toast doesn't say it again, and dismisses the toast that said it was made (§7.10) |
| not in the store, yours, `missingState == .wait` | Waiting |
| … `== .offline` | `MissingRecordView(why: .offline, title: "This tracker isn’t on this device yet")` / `It needs a connection to load. It will open once you are back online.` with `All trackers` |
| … `== .failed` (the load came back failed or partial, so the absence proves nothing) | `MissingRecordView(why: .failed, title: "This tracker didn’t load")` (its own line, Try again, then `All trackers`) |
| … `== .gone` and its link names a space this session doesn't read (`OwnSpaceStateViewModel`, the port of `OwnSpaceRecord.jsx#useOwnSpaceState` over `SpacesView.ownSpaceRecordState(uri, spaces, online:, covered: SpaceStore.typeCovered(type), listed: SpaceStore.allSpaceUris contains the space)`) | **Can't be opened here** (`OwnSpaceRecordView`, below): never gone, since a whole load that never read its space proves nothing (rule 9) |
| … `== .gone` (a whole load came back without it) | `MissingRecordView(why: .gone, title: "This tracker is gone")` / `It may have been deleted, here or on another device.` with `All trackers`; announced when it replaces the loading page |
| `suffix == .history` | **History page**: sub-page titled `History` (VoiceOver hears `History, {name}`, one label over the drawn word), back to the tracker (its name), a `LoadNoticeView` (§7.10, the stale words `This history may be out of date.`), then `FullHistoryView` (§7.5) |
| else | `TrackerPageView` |

**`OwnSpaceRecordView`** (00 §4.3's `Tracker/OwnSpaceRecordView.swift`;
the page and its settings, §10.2, use it): one of yours whose link names a
space this session doesn't read. `ownSpaceRecordState` answers, first that
applies:

- the spaces check still out → wait (the skeleton);
- private spaces don't work on this account (the check answered no): a
  sign-in that doesn't cover them yet (`not-granted`, `scope`) → `This
  tracker can’t be opened here` / `It’s kept in your private space. Sign out
  and back in to open it.` (`It’s kept in a private group. Sign out and back
  in to open it.` in a group this app made, `It’s kept in a group. …` in an
  Open Social group); any other no (`env-off`, `refused`, `pds`) →
  `This tracker can’t be opened here` / `It’s kept in your private space,
  and private spaces aren’t available on this account.` (`… in a private
  group, …`, or `… in a group, …` in an Open Social group);
- the check had no answer → `Couldn’t check whether private spaces work
  here` (`Couldn’t check whether groups work here` in a group) / the gate's
  line, with `Check again`;
- this sign-in doesn't cover the space's type → `This tracker can’t be
  opened here` / `… Sign out and back in to open it.`;
- the space isn't one the store reads your records from
  (`allSpaceUris`), while the listing of your spaces didn't come back whole
  (`ownListing` for a group, the probe's error for your own space): while
  that listing is out → wait; offline → `This tracker needs a connection` /
  `It’s kept in your private space. Opening it needs a connection.`; else →
  `This tracker didn’t load` / `It’s kept in your private space, and it
  couldn’t be read just now. Try again later.` (`… in a private group, …`,
  `… in a group, …` in an Open Social group) with Try again;
- otherwise nil: it was read, so gone is gone.

Drawn as `MissingRecordView` (live): the didn't-load case `why: .failed`
with Try again, the offline case `.offline`; every other case `.unread`, its
action `Check again` (secondary sm, busy `Checking`, disabled offline) where
the check had no answer, else the way on, `All trackers`. Check again and Try again both run `SpaceStore.refresh(force: true)`
(busy until it answers). Once it can be read again, the page waits for the
store's next load to settle (at most 15 s, `SETTLE_MS`) rather than saying
gone in between.

Every state card sits on a sub-page titled `Tracker` with the back to
`Trackers`. While one of yours is missing after a failed first load
(`status == .error`: the failed and offline cards) the view holds
`.loadErrorCard(active: true)`, so file 11's app-wide toast stands aside.
`MissingState` is TrackerKit's `TrackerPage.missingState` over
the store's `status`, `loadedAt`, `settledAt` and `online` (05 §2.5.8):
a cached snapshot makes the store ready at once, so "gone" waits for a
whole load to come back without it.

**`TrackerSkeleton`** (the page while it loads, also someone else's while
its read is out): the page's own shape, so only the colour and the words
change when the tracker lands. The `SolidHero` band in the skeleton's
neutrals (`--l-solid` = `sunken`, on-solid `ink`) with the back row, an
empty glyph circle, the name as a block (50% wide, 24 high), the figure
label (72 × 12) and the figure (120 × 48, radius 12); someone else's has no
figure and an eyebrow block (150 × 12) over the name. The panel holds a
`Loading` labelled `Loading the tracker` with three `SkeletonRow`s. The
`h1` says `Tracker` to VoiceOver until the name is known.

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
   and an `Edit` text button labelled `Edit {name}` → `openTrackerSettings
   (uri)`); the title row (a 44 pt circle with the glyph at 24, the name as
   the `h1`); `Archived` as the description when archived; the figure
   block from `heroModel` (§7.6): label (`This week`), value (`14.1`), unit
   (`of 20 km`), the on-solid progress bar, the note (`5.9 km to go this
   week.`).
2. **`SolidPanel`** rising 24 pt over the band: first a `LoadNoticeView`
   (§7.10) with the stale words `These figures may be out of date.` (only
   after a refresh that failed: the store `ready` from this device's copy,
   `settledAt` set, `loadedAt` nil, online; a failed first load is file 11's
   app-wide toast, so this line says nothing then), then
   `TrackerBodyView(history: true, conflicts: true)` (§7.3).
3. **The foot as the page's bottom bar** (when there is a main action, a
   quick pick or a reason): pinned with `.safeAreaInset(edge: .bottom)`,
   `page` background, a hairline on top, padding 12/16 and bottom max(30,
   safe area + 12): `TrackerFootView(size: .lg)` (D6 "5 km · Log a run").
   The tab bar is hidden on this page while the foot shows
   (`.toolbar(.hidden, for: .tabBar)`), as the web hides it
   (`data-tabbar="off"`); a focused control scrolls clear of the bar
   (`scrollPadding`), and toasts sit above it (file 11 §2.10).

Native chrome: keep the system navigation bar for the back button
(`‹ Trackers`) and put `Edit` and the sync words in its trailing items,
with `.toolbarBackground(.hidden, for: .navigationBar)` and
`.toolbarColorScheme(.dark)` (`.light` for mustard, whose on-solid is ink)
so the items read on the solid; the hero then omits its own back row. The
solid extends under the status bar.

**iPad** (no artboard; the build): the hero is a rounded card (radius 30)
at the top of a centred column (max `content-max` + padding); under it, the
panel without overlap: first the same `LoadNoticeView`; then, for a timer,
the double-stop cards (`TimeConflicts`); then the foot **in flow**
(`TrackerFootView(size: .md)`,
max width 560, 16 above and 24 below); then two columns: the body (`flex
999 1 520`) and a rail (300 to 400 pt) holding the history
(`TrackerHistorySection`). The body is drawn with `history: false,
conflicts: false`.

### 7.3 The body (`TrackerBodyView(tracker, compact:, headingLevel:, editable: true, history: true, conflicts: true, locked: false)`)

`locked` (the page's and the inspector's `closedLockOf(tracker) != nil`: its
group is closed to you, and the foot says why, §7.4): the project's steps,
the history and the journal read only (no `Edit`, no `Delete`, no `Edit
steps`), today's sessions have no menu, and the running clock and the
match in play keep no Discard or Change (§8.1, §8.4). The full history page
draws `FullHistoryView(editable: !locked)` the same way.

In order (sections 24 pt apart; 20 pt in the compact inspector, where
section titles become 14/20 at 700 `dim` and lose their 44 pt head):

1. compact only: **`TrackerFigure`** (the inspector's figure, DD3): label
   14/20 at 700 `dim`, the figure 40/44 display 800 with its unit 16 at 700
   in `l.ink`, the `ProgressBar` in the label colour, the note 14/20 at 600
   `ink2`.
2. time: **`TimeTopView`** (§8.1): double stops (when `conflicts`), the
   clock running here, or the line about one running elsewhere.
3. game: **`GameTopView`** (§8.4): the match in play.
4. project: **`ProjectStepsView`** (§8.3) instead of the month.
5. not a project: **`MonthSection`** (§7.3.1).
6. **`AboutRows`** (§7.3.2).
7. number, not compact: **This week** figures (§8.6).
8. time: **`TimePartsView`** (§8.1).
9. dataset, not compact: **Last session** and **Best** (§8.5).
10. game: **`GamePartsView`** (§8.4).
11. `history` and not a project: **`HistorySection`** (§7.5); a list
    tracker's non-compact history is its **Journal** (§8.2).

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
- With nothing ever logged (no entry has a date) the month has no meta:
  the head and the history say so (one fact, one place).
- Month meta words (`monthMeta`): time `{1h 06m} · {n} day(s)` / `Nothing
  yet`; list `{n} {notes|entries|picks}` / `No notes yet` (`No entries
  yet`, `Nothing picked yet`); dataset `{n} session(s)` / `No sessions
  yet`; game `{n} played` / `No matches yet`; number: `Nothing yet`;
  toggle `{n} day(s) done`; rating `Average {3.3} · {n} day(s)`; a count, a
  counted source or a summed goal `{47.6 km} · {n} day(s)`; else `Average
  {71.4 kg} · {n} day(s)`.

#### 7.3.2 About rows (`AboutRows`; D6 "Asked in · Goal · Who can see it")

A `List` (label `About this tracker`) of `ListRow(size: .md)` with a
chevron and a target when `editable`:

| Row | Value | Shown | Opens |
|---|---|---|---|
| `Asked in` | `askedIn(t, checkins).words`: `Evening check-in`, `Evening check-in, paused`, `Evening and Morning`, `{n} check-ins`, `{n} paused check-ins`, `A check-in`, `Not in a check-in` | not for a connected tracker or one in a space (`never`) | the one check-in's setup (`openCheckinSetup(id)`), else the check-ins list |
| `Goal` | `goalRowWords`: `20 km a week`, `No goal`, … (§10.4) | not for a project | settings `goal` |
| `Finish by` | `28 Nov · 6 weeks left` / `Not set` | project, when set or editable | settings `input` |
| `Counts` | the source's plain name (`Bluesky posts`, …; `sourceOf(collection).name`) | connected | settings `connection` |
| `Who can see it` | an icon (globe / eye-slash / lock, 16) + `SpacesView.trackerVisibility(visibilityOf(t), group:)`: `Public` / `Off your profile` / `A private space` (your own) / `A private group` (a group, either kind) / `Open to anyone` (globe: a hosted group its admins opened) | always | settings `sharing` |

In a space, a `PrivacyNote(kind: .space(notEncrypted: SPACE_COPY.notEncrypted))`
under the rows, led for your own space by `Only you can ask for {name}.`
(`this tracker` with no name), and for a group by its kind's lead
(`SpacesView.groupPrivacyLead(row)`: `ownGroupLead`, `hostedLead`, or
`hostedOpen` once opened), then the not-encrypted sentence (D-8, one
constant).

### 7.4 The foot (`TrackerFootView`; `mainAction`, `presetWrite`)

**Locked** (`lock = SpacesView.closedLockOf(tracker)` non-nil: one of yours
in a group closed to you; the page, its foot on both layouts, the board's
inspector and the log sheet share it): the foot is `LockedFoot`, whatever
kind the tracker is. First the line `lock.line`
(`SpacesView.closedTrackerWords(code)`: `The group it’s in isn’t open to you
any more, so you can’t log to it or edit it.` (`not-member`), `[App name]
isn’t open to its group’s members right now, so you can’t log to it or edit
it.`, `The group it was in was deleted, so you can’t log to it or edit it.`,
`The group it’s in is switched off, so you can’t log to it or edit it.`,
else `The group it’s in can’t be opened here, so you can’t log to it or edit
it.`; 14/20 at 600 `dim`), then the quick pick and the main action
`mainAction` gives, each in reach but writing nothing: described by that
line, `.accessibilityHint` carrying it, and a press toasts the line (info).
**Stop**, on a clock that was running when its group closed, is the one
that still works (`stopClockWithToast()`; the store keeps the session on
this device rather than lose it), and the line then ends ` Stop still
works, and keeps the session on this device.` (`CLOSED_STOP_WORDS`).
Deleting the tracker still works (More, §10.10). Otherwise:

A row (8 apart): the quick pick at its natural width, then the main action
`full`. A timer's foot is `TimeFootView` (§8.1) and a game's `GameFootView`
(§8.4), unless archived (then Unarchive). TrackerKit
`TrackerPage.mainAction(tracker, entries, running, ctx:, now:)` →
`(main, quick, reason)`:

| Tracker | Main (`Button(.label)` in the tracker's colour) | Quick pick | Reason (when there is no main or quick) |
|---|---|---|---|
| archived | `Unarchive` → `store.toggleArchive(t)` | none | (`Archived. Unarchive it to log again.`, not shown since main exists) |
| number, connected | none | none | `It logs itself, so there’s nothing to log by hand.` |
| time | `Start` / `Stop` | `Add past` (secondary, label `Add past session for {name}`) | |
| list | `Pick one` (choice) / `Write an entry` (composer) / `Add a note` (note) → log sheet | none | |
| dataset | `Log {name}` → log sheet | `Same again` (label `Same again: {Thursday}’s session` / `Same again: the last session`) when there is a last session | |
| game | `Log a match` (only when archived falls through; otherwise GameFoot) | | |
| project | `Mark {next step} done` (`Mark the next step done`) → `store.toggleMilestone(t, id)`; the next is the first undone **manual** step | none | none: with no steps, or every manual step done, there is no foot at all (the page's Steps section adds the first, §8.3) |
| number · rating | `Rate {name}` → log sheet | none | |
| number · toggle | `Log {name}` → log sheet | `Mark done` / `Done` (a `Pick` drawn with the chosen ring when done today; label `Mark done: {name} today` / `Done: {name} today. Undo`, starting with the words it shows, WCAG 2.5.3) → `tapToggle` | |
| number · counter | `Log {name}` | `+{step}` (label `Add {step} to {name}`) → `stepCounter(t, toStored(step, scale) || 1)` | |
| number · amount (`value`, or a legacy `timer` input) with a preset | `Log {name}` | the first preset **that has a value** (`presets.first { $0.value != nil }`): its label, else `5 km` / `+5 km` (an `add` preset) → `presetWrite`: a summed reach goal (or an `add` preset) adds to today, else sets today; label `Add {5 km} to {name} today` / `Log {5 km} for {name} today` | |
| number · amount without presets | `Log {name}` | none | |

D6 draws the main action as "Log a run"; the build says `Log {name}`
("Log Run", "Log Water"), and the owner decided for the build's words
(2026-10-20, spec.md §5 `Button`: a free-text name doesn't make a verb
phrase).

After a preset: toast `Added {5 km} to {name}` / `Logged {5 km} for
{name}` (success, 2.5 s). After `Same again`: `addRow(t, fields:)` for each
of the last session's rows, then toast `Logged the same row again` /
`Logged the same {n} rows again` (success, 2.5 s). Name fallback `Tracker`
in the foot, `This tracker` in the model.

Rendering: a `sheet` quick pick is a secondary `Button`; every other quick
pick is a `Pick(color:, size: .lg/.md)`. A yes or no's pick changes its
word (`Mark done`, then `Done`), so it is not a toggle: no `.isToggle` or
`.isSelected`; done today it keeps the chosen look (a 2 pt inner ring in
`l.ink`, as `Pick`'s selected ring) and its label says what a press does.
With no main and no quick: the reason as a 14/20 at 600 `dim` line, or
nothing. At AX sizes
the row becomes a column (`ViewThatFits`). Haptics: `.impact(.light)` on
a quick pick; the store's own `haptic()` calls for toggle, step and
milestone (file 10 §5.7).

### 7.5 History (`HistorySection`, `HistoryList`, `FullHistoryView`; `historyItems`, `utils/entryActions.js`)

- Section title: `Recent` (compact inspector, 3 items), `History` (page, 10
  items); a list tracker's page shows its **Journal** instead (§8.2). With
  more entries than shown: the section action `See all` →
  `openTracker(uri, suffix: .history)`.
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
  700 `dim`) and the photos (not in the inspector; §7.7); then, on the page,
  a `MoreMenu(label: "Change the entry from {day}, {at}")` (`Change the
  entry from Thu 15, 20:41`; `at` is the item's start or created time that
  tells two entries of a day apart, none for a number, which has one entry
  a day: `Change the entry from Thu 15`) with `Edit` and `Delete`.
- `Edit` is offered only when the tracker takes hand logs
  (`refusalFor(t) == ""`: not archived, not connected, not a project) and
  opens the log sheet on that entry (`openLogSheet(trackerUri:, date:,
  rkey: nil for number else entry.rkey, edit: true)`); a game's Edit opens
  `MatchSheet` (§8.4). The whole menu is absent for a connected number
  tracker (its entries follow their source).
- `Delete` (`EntryActions.deleteEntry` with the store calls injected):
  number `clearDay(t, date)`, time `deleteTimeEntry`, list
  `deleteListEntry`, dataset `deleteRow`, game `deleteGameSession`. An
  entry with photos asks first (`DeletePhotosSheet`, §8.2) and has no Undo:
  toast `Entry and its photo deleted` / `Entry and its {n} photos deleted`
  (info). Otherwise toast `Entry deleted` (info, 6 s) with `Undo` →
  `store.restoreEntry(t, entry)`. Toast only once the entry is really gone
  (the store refuses some deletes quietly). Afterwards VoiceOver focus goes
  to the menu of the row now in its place, else the one before, else the
  section heading.
- **Full history** (`…/history`): section title `{n} entry` / `{n}
  entries`, 50 at a time, then `Show older entries` (secondary sm, +50);
  after a press VoiceOver focus moves to the first newly shown row's menu
  (else the row), since the last page takes the button away (`focusRowAt`).
  With no entries, only the line `Nothing logged yet.` (no `0 entries`
  title: the page's title is History). A list tracker's full history is its
  journal in full (§8.2).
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
| game | `This week` | `{n}` · `played` | | `{w} win(s) this week.` / `No matches this week.` |
| number, reach | `Today` / `This week` / `This month` (by scope), else `Latest`, `Average` or `So far` | `{x}` · `of {target} {unit}` | x / target (not for a decrease) | `{5.9 km} to go{ this week}.` / `Goal reached{ this week}.`; decrease: `At or under {70 kg}.` / `{1.4 kg} to lose.`; latest with nothing: label `Latest`, note `Nothing logged yet.` (`Nothing synced yet.` when connected) |
| number, streak | `Streak` | `{n}` · `day(s)` / `week(s)` / `month(s)` | | toggle `Done today.` / `Not done yet today.`; else `{2 km} today.` / `Nothing yet today.` |
| number, limit | `Today` / `This week` / `This month` | `{x}` · `of {target} {unit}` | x / target | `{1} left today.` / `Over by {1} today.`; a zero limit: label `Clean for`, `{n}` · `days`, no note |
| number, range | `Latest` | `{x}` · `{unit}` | | `In your range.` / `Outside your range.`; none: `Nothing logged yet.` |
| number · rating, no goal | `This week` | `{3.3}` · `average` (nil when none) | | `Today: {Good}, {4}.` / `Not rated today.` / `Nothing rated this week.` |
| number · toggle, no goal | `This week` | `{k}` · `of {d} day(s)` | k / d | `Done today.` / `Not done yet today.` |
| number · counter or counted source, no goal | `Today` | `{n}` · `{unit}` (`1 post`) | | `{12 posts} this week.` |
| number · amount, no goal | `Latest` | `{71.4}` · `{kg}` | | `Logged today.` / `Logged {yesterday|Thursday|12 Oct}.`, or with two readings this month `+{0.6 kg} this month.` / `−{0.6 kg} this month.` / `No change this month.`; none: `Nothing logged yet.` / `Nothing synced yet.` |

A connected tracker whose last forward sync couldn't count
(`store.connectionNote(for: uri)` `uncounted` or `undated`, §10.9) has no figure
for today or the week, which would print a 0 or a short total as a fact
(rule 9): `notedHero` empties the label, value, unit and bar and makes the
note `New ones aren’t being counted.` (the compact inspector figure too;
the `Counts` row says nothing more: one fact, one place). The tile does
the same (`notedTile`, §4.4).

VoiceOver: the figure block reads as one element, `"{label}, {value}
{unit}. {note}"` (e.g. "This week, 14.1 of 20 km. 5.9 km to go this
week."); the bar is hidden.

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
- **Shown from this device's copy after a refresh that failed**: the
  panel's first line `These figures may be out of date.` with Try again
  (§7.2); the page works as normal.
- **Signed out**: never this page; a visitor reads the public page (§9.4).
- **Archived**: description `Archived`; the foot is `Unarchive`; history
  rows keep `Delete` but lose `Edit`; time sessions lose their menu; steps
  are disabled; the match in play keeps its scorecard read only.
- **Connected (auto-tracked) number**: no foot action (the reason line),
  no history menu, `Counts` row, no `Asked in` row.
- **In a space**: `Who can see it` as §7.3.2 (`A private space`, `A
  private group` or `Open to anyone`) with the note; no `Asked in` row.
- **Its group closed to you** (`SpacesView.closedLockOf(tracker)` non-nil):
  the page only reads, as §7.4's locked foot says: the foot's controls in
  reach but writing nothing, Stop on a running clock the one write that
  goes; the steps, the history and today's sessions read only (no Edit, no
  Delete, no Discard), the match in play read only; nothing else hides.
- **Held until it can sync** (a `stale` held code): the page shows as this
  device last had it; `LoadNoticeView`'s stale words appear only after a
  refresh that failed, as for any tracker.

### 7.9 Accessibility

- One `h1` (the name). Section titles are headers at `headingLevel` (h2 on
  the page, h3 in the inspector).
- The month grid is one image element with its sentence; the about rows are
  buttons with value; the foot's `Mark done` / `Done` is a plain button
  whose label changes (§7.4), never a toggle.
- Running time is a timer (`.updatesFrequently`) whose label is spoken in
  words (§8.1).

### 7.10 The shared state views (`screens/shared/MissingRecord.jsx`, `LoadNotice.jsx`)

Used by the list and the board (§2.7, §4.5), a linked board (§5.1), a
tracker's page and history (§7.1, §7.2), someone else's tracker (§9.2) and
the settings (§10.2); file 13's activity page and unresolved links can
reuse them. Every error is said in plain words (spec §10.5), never an
exception's message.

- **`TryAgainButton(size: .lg, variant: .secondary, onRetry: nil, busy:
  false)`** (`.lg` because the web passes no size to `Button`, whose
  default is `lg`: the list's failed card, §2.7): `Try again`. Without `onRetry` it runs `await store.refresh()`
  and stays busy (busy label `Loading again`) until that answers, and also
  while `store.retrying` is true (the store loading again on its own after
  a failed load: the reconnect and foreground resyncs); with `onRetry` it
  calls that and is busy while `busy`. A press while busy does nothing.
  When what the retry brought replaces the button while it held VoiceOver
  focus, focus moves to the screen's title (the `h1`), never to nothing.
- **`MissingRecordView(why:, title:, message: nil, action: nil, onRetry:
  nil, busy: false, live: nil)`**, `why` ∈ `.failed`, `.offline`, `.gone`,
  `.refused`, `.unread`: an `EmptyState` with the title and message.
  `.failed` and `.refused` are errors (icon `.alert`, ink); `.offline` takes
  the offline icon and offers no Try again (it waits for the connection);
  `.gone` has no icon; `.unread` (a record in a space this session doesn't
  read at all: `OwnSpaceRecordView`, file 13's activity page) has no icon and
  no Try again of its own (its `action` may be Check again). `.failed` puts `TryAgainButton(size: .sm, onRetry:, busy:)`
  before the `action` (a way on, such as `All trackers`), and its message
  defaults to `The server didn’t answer. Check the connection and try
  again.` (`FAILED_LINE`). `.failed`, `.offline`, `.refused` and `.unread`
  replace what was on screen, so they are announced; `.gone` is announced when
  `live` says so (it replaced a loading state).
- **The made toast.** New tracker (§11.7), Duplicate (§10.10) and Track
  this too (§9.3) keep the id `ToastCenter.push` returned for their "made"
  toast under the new tracker's URI, for this launch only (app side,
  `MadeToasts.note(uri, id)`; the web passes it as the navigation's state,
  `madeState`, valid for that page load). A `.refused` card for that URI
  calls `ToastCenter.dismiss(MadeToasts.take(uri))`, so the toast that said
  it was made goes when the page says it wasn't saved (one fact, one place).
- **`LoadNoticeView(notice:)`** over `loadNotice(store, total:, online:,
  stale:)` (pure, §13.1) → `(text, retry, offline)?`: one ink line (14/20
  at 600) with an 18 pt alert icon on its first line (the offline icon when
  offline), 8 apart, and, when `retry`, `TryAgainButton(size: .sm, variant:
  .text)` after the text, wrapping under it in the text's column. With
  nothing to say it takes no room but stays in the hierarchy as a status
  element, so words that arrive are announced. The rule: `total == 0` →
  nil; `status == .error` → online `Your other trackers didn’t load.`
  (retry) / offline `Your other trackers load once you’re back online.`
  (offline, no retry); `status == .ready`, `settledAt != nil`, `loadedAt ==
  nil` and online → `stale` (default `These may be out of date: [App name]
  couldn’t read them all.`; the page, its history and its settings pass their own
  words) with retry; else nil.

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
   (not the inspector, and not when its group is closed to you: Stop in
   the foot still ends it, but nothing here throws it away, and its Undo
   couldn't put it back) has `Discard` (text sm, close icon, label `Discard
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
  (not archived, and not when its group is closed to you: then today's
  sessions only read, as History's do) a `MoreMenu(label: "Change the
  {17:30} session")` with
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
  each day a subsection with a header (h3) `Today`, `Yesterday`, or the
  weekday and date in the user's locale (`Thursday 15 October`, plus the
  year when not this year).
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
  date:, rkey:, edit: true)`). `Delete`: allowed even when archived. Neither
  when its group is closed to you (the body's `locked`: the journal, like
  the history, reads only).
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
- More: `Show older notes` (`entries`, `picks`), secondary sm, +25; after a
  press VoiceOver focus moves to the first newly shown entry's menu (else
  the entry), since the last page takes the button away.
- A day is not a container of its own (no label): its header leads it, so
  the rotor's landmarks are not crowded with one per day.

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
  right, full), each inert at its end; with one, `Close` (secondary full).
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
photos (`Journal.spacePhotosWords(space)`): `Photos can’t go in your private
space yet.`, in a group this app made `Photos can’t go in a private group
yet.`, in an Open Social group `Photos can’t go in a group yet.`

### 8.3 Project: the steps (`project/ProjectSteps.jsx`, `LinkStepSheet.jsx`; `useProjectSteps`, `utils/projectSteps.js`, `utils/project.js`)

`SectionBlock(title: "Steps", action: "Edit steps" / "Done")` (the action
only when there are steps and you can change them: editable, not archived,
not the inspector). The count is the head's (`6 of 12`), so the section
repeats no count.

- No steps: when you can change them, no line at all (the head says `No
  steps yet.` and the `Add a step` field below is the way on, one fact,
  one place); read only, the line `No steps yet.`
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
  - Disabled (greyed) only when not editable or archived; `locked` (its
    group closed to you) makes the steps not editable: they read only, with
    no `Edit steps` and no add.
  - Step lines: `Linked to {Run} · {14.1 of 20 km}`; `Done · linked to
    {Meditate} · {13-day streak}`; `Linked, but that tracker is gone`;
    `Linked, still loading`; `Linked, but that tracker has no goal`;
    `Done {15 Oct}`; `Due {27 Oct}`.
- **Pace** (`paceLine`, needs a start and a finish date): `On pace for {28
  Nov}.` / `Behind the pace for {28 Nov}.` / `Past {28 Nov}, with steps to
  go.`
- **Add a step** (can change, fewer than 100): `ConceptField(label: "Add a
  step", placeholder: "Next step", maxLength: 200)` with a trailing `+ Add`
  text button (inert while blank); Return adds; a blank add shows `Name the
  step first.`; after adding the field clears and keeps focus. Then, when
  some tracker has a goal (`linkCandidates`), `Add a step linked to a
  tracker` (text, plug icon) → `LinkStepSheet(adding: true)`. At 100:
  `That's 100 steps, the most a project holds.`
- **Edit steps** (in place): an ordered list labelled `Steps, in order`;
  each row a field `Step {i}` (hint = its line) that saves on Return or on
  leaving the field (a blank rename reverts; Esc reverts unsaved text),
  `Move {name} up` / `Move {name} down` (inert at the ends), and a
  `MoreMenu(label: "More for {name}")`: `Link to a tracker` (or `Change the
  link`), `Unlink it` (linked), separated `Remove`. `{name}` is the title or
  `Step {i}`. Remove → `store.removeMilestone` then toast `Removed {title}`
  (`the step`) (info, 6 s) with `Undo` (puts it back at its index via
  `updateTracker(milestones:)`); focus moves to the field now in its place.
  Native: `List` with `.onMove` and `.onDelete` in edit mode plus the same
  accessibility actions.
- Writes (`ProjectStepsModel`, port of `useProjectSteps`): each reads the
  project's **current** record (`store.trackerByUri(uri)`) so quick edits
  never undo each other; titles are clamped to 200 graphemes and 400 UTF-8
  bytes (`clampStepTitle`); `addMilestone`, `addLinkedMilestone(t,
  trackerUri:, title:)` (a blank title becomes `linkedTitle(candidate)`,
  e.g. `Run 20 km a week`, else `Linked step`), `renameMilestone`,
  `moveMilestone(t, id, ±1)`, `relinkMilestone(t, id, uri or "")`,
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
  someone|Solo} · since {19:40}")` with actions (not archived, and not when
  its group is closed to you: `readOnly`, which also makes the scorecard read
  only and leaves out the who sheet): `Change`
  (versus only; label `Change who you are playing`) → `WhoSheet(title:
  "Change who you're playing", submit: "Save", busy: "Saving")` →
  `store.setGameOpponent`; and `Discard` (close icon, label `Discard this
  match`) → `store.deleteGameSession`, toast `Match discarded` (info, 6 s)
  with `Undo` → `restoreEntry`; focus moves to `Start a match`. Then the
  `ScorecardView`.
- Inspector: the section with one line `{vs Sam} · {112 to 98} · since
  {19:40}`.
- Keep the screen awake while the match is on screen (page, not archived,
  not read only):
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
   12. Sam 9.`
4. Points game (editable): **`RoundForm`**: one fieldset per side (`You`,
   the opponent; the legend hidden when solo), a control per round field:
   toggle → checkbox with its label; choice → `SelectMenu` with `Pick
   one` first; number/duration/rating → a numeric `ConceptField` with its
   unit (`.keyboardType(.decimalPad)`); text → a text field (max 300). With
   one field per side the field labels hide (the legend names the side).
   Errors after a try: `A number, like 12 or 7.5` on the bad field;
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
  to add a mark this turn.`): rows 20, 19, 18, 17, 16, 15, `Bull`; columns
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
name")` (focused on open except on touch, where VoiceOver lands on the
title), Return submits; `Played before` with up to four recent opponents as
a `PickGroup`; the privacy line (`privacyFor(t, "match")`): `{name} is
public, so this match will be too.` / `{name} is off your profile, so this
match is too. It can still be looked up.`; in a space
(`TrackerPageLog.privacy(for:what:group:)`, the web's `privacyFor`, `group` the spaces store's
row): your own `{name} is in your private space, so only you can ask for
this match.`, an app-made group `{name} is in a private group, so only its
members can ask for this match.`, a hosted group `{name} is in a group, so
only the people its admins let in can ask for this match.`, a hosted group
opened to anyone `{name}’s group is open to anyone, so anyone can read this
match.` (each + the not-encrypted sentence); foot `Cancel` and `Start` (label colour, busy `Starting`).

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
correction: keeps the end and the day, never shares).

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

The foot's `Same again` repeats the last session (§7.4).

### 8.6 Number (`TrackerBody.jsx#NumberWeek`; `weekStats`)

Page only: `This week`, a list labelled `This week in figures` of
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

---

## 9. Someone else's tracker (`RemoteTracker.jsx`; `useRemoteRecord`, `useSpaceRecord`)

Shown at a tracker's permalink when the record is not in your repo, and,
signed out, for every tracker (§9.4). Read only, with **Track this too**
(D15) to make your own copy when you are signed in.

### 9.1 Reading it

- Public (`useRemoteRecord` → `RemoteRecordModel`): `IdentityResolver.
  getRecordFromPds(did, collection: nsid, rkey:)` (03-services; the web's
  `utils/didResolver.js#getRecordFromPds`; PDS, unauthenticated), giving
  `(record, status, busy, retry)` with `status` ∈ `idle`, `loading`,
  `ready`, `offline`, `missing`, `failed`. `missing` is an answer of no
  (no record: `nil`; or a throw `TrackerPage.remoteReadFailure` reads as
  `.missing`, 05 §2.5.8: no such record or account); `failed` is no answer
  (a network error, a server error, a timeout), which `retry()` reads
  again. Offline it starts no read (`offline` until it has one); back
  online it reads again without blanking what it showed; a failed re-read
  leaves a shown record shown. A retry keeps the failed state on screen
  with `busy` set, so the Try again that asked keeps VoiceOver focus. A
  record read for another address is never shown. Idle without all of did,
  nsid and rkey, and while `space` is set.
- In a space (`useSpaceRecord` → `SpaceRecordModel { status, reason,
  record, busy, retry(), open() }`): another member's repo in a space needs a
  space credential, which only the backend holds, so it reads through
  `/spaces/read` for that one member and that one collection
  (`SpaceService.readAcrossMembers(space:, collections: [nsid], dids:
  [did])`, 03 §2.4.7 and §3.8, NET), then the one record whose `did`, `rkey`
  and collection match. Status `idle | loading | ready | unavailable |
  confirm`. Before any read it decides whether to try at all, in this
  order:
  - the URI isn't a record in a space → `unavailable`, `missing`;
  - signed out → `unavailable`, `signedout` (no session holds a credential,
    and the spaces store never starts);
  - the spaces store not known yet → `loading` (it waits);
  - spaces don't work on this account, or the client can't read spaces →
    `unavailable`, `unsupported`; but where the spaces check got no answer
    (`reason == nil`) that isn't "off": `error` online (and `retry()` asks
    the store to check again, `SpaceStore.refresh(force: true)`), `offline`
    offline;
  - another app's kind of space (not one of this app's three types) →
    `app-refused`;
  - someone else's personal space → `personal`;
  - a group that isn't one of yours this session
    (`SpaceStore.linkState(space) == .confirm`) → `confirm`: nothing read;
    `open()` says to (`SpaceStore.confirmLink(space)`), then reads;
    `retry()` reads nothing while it asks;
  - offline → `offline`.

  A read answers `ready` (the record), `unavailable` `partial` (the read
  came back partial or truncated without it), `missing` (a whole answer
  without it) or a failure worded by `SpacesView.spaceReadReason(error)`: a
  refusal's own code (`not-member`, `deleted`, `deactivated`, `scope`,
  `app-refused`, `version`, `unknown-host`, `closed-to-members`), `signin`
  (this app's session with you lapsed: sign in again, never "you aren't a
  member"), `refused` (a 401 or 403 with no code), else `error`. What it
  read it keeps: going offline only stops a read from starting, back online
  it reads again without blanking, and a failed or partial re-read leaves
  the record shown (`busy` set meanwhile, so the Try again that asked keeps
  focus). Only an answer without it, or a refusal, takes it away.
- The way back: in a group the spaces store has a row for
  (`SpaceStore.groupRow(for: space)`), the group page (labelled by its name:
  `labelsBySpace`, the row's name or a hosted group's handle, else
  `Group`); else the owner's profile (`Profile`); else Friends (`Friends`).
  Signed out, §9.4's.
- Blocks: the blocked-by read (13 §1.3's `BlockedBy`, the port of
  `useBlockedBy(viewer, owner)` over the AppView: `known`, `failed`, `busy`,
  `retry`) must answer before a
  tracker it could show is shown (not for your own, and known at once
  signed out, with no viewer). While it is out the page stays on the
  skeleton; when it failed the page fails closed (§9.2), so a blocked pair
  never sees the tracker meanwhile.

### 9.2 States

- **You blocked the owner**: sub-page titled `Tracker`; `EmptyState(icon:
  .block, title: "You blocked {person}", message: "You won’t see each
  other’s check-ins, likes or replies here.")` with `Unblock` (secondary
  sm) → `store.unblockUser(did)`. `{person}` = display name, else
  `@handle`, else `this account`.
- **They blocked you** (once the AppView can say): `This tracker isn’t
  available` (announced) / `You and this account can’t see each other’s
  check-ins, likes or replies here.`
- **Loading** (the read `idle` or `loading`, or the blocked-by read still
  out): `TrackerSkeleton(remote: true)` (§7.1: no figure, an eyebrow
  block), back as §9.1.
- **Not shown** (always after the loading page, so every one is announced;
  a sub-page titled `Tracker`, back as §9.1), one `MissingRecordView` with
  Try again reading again what didn't answer (the blocked-by read, else the
  record; busy while that read's `busy`):
  - `why: .offline`, title `This tracker needs a connection`, message `It
    opens once you’re back online.` (the read `offline`, or the blocked-by
    read failed while offline);
  - `why: .failed`, title `This tracker didn’t load`, message `Its owner’s
    server didn’t answer. Try again in a moment.` (the read `failed`), or
    the default `FAILED_LINE` (the blocked-by read failed online);
  - `why: .gone`, title `This tracker is gone`, message `It may have been
    deleted, or the link is wrong.` (the read `missing`), or `It isn’t a
    kind of tracker this app can show.` (the read answered, but the
    collection is no tracker substrate or the record has no value).
- **Asks first, in a group** (`status == .confirm`): the whole page is 13
  §1.4's `SpaceLinkConfirmView(name: "tracker", uri: space, back:, onOpen:
  open)`: `Open this group?`, the group's address, `Opening it tells
  whoever runs the group who you are.`, `Back` and `Open it`.
- **In a space, not shown** (after the loading page, a `MissingRecordView`
  as above): `why` is `.offline` for the reason `offline`, `.failed` (with
  Try again → `retry()`) for `error` and `partial`, else `.gone`; titles
  `This tracker needs a connection`, `This tracker didn’t load`, and for
  `.gone` `This tracker can’t be shown`. The message is
  `SpacesView.remoteSpaceWhy(reason, group:)`, where `group` is the
  space's group kind (`GroupKind?`, `RemoteTracker.jsx:192`; a group is
  never called a space): the place reads `a private group` in a group this
  app made, `a group` in an Open Social group (its admins decide who reads
  it; final sweep S2), else `a private space`. The table shows a group this
  app made; in an Open Social group each `a private group` reads `a group`
  (`It’s kept in a group, and only its members can open it. This account
  isn’t one of them.`):

  | Reason | Message (in a group this app made) |
  |---|---|
  | `unsupported` | `It’s kept in a private group, and private spaces aren’t available on this account.` |
  | `personal` | `It’s kept in someone’s own private space, which only they can open.` |
  | `offline` | `It’s kept in a private group. Opening it needs a connection.` |
  | `refused`, `not-member` | `It’s kept in a private group, and only its members can open it. This account isn’t one of them.` |
  | `closed-to-members` | `It’s kept in a group, and [App name] isn’t open to its members right now.` |
  | `deleted` | `It was kept in a group that was deleted.` |
  | `deactivated` | `It’s kept in a group that is switched off right now.` |
  | `scope` | `It’s kept in a private group. Sign out and back in to open it.` |
  | `app-refused` | `It’s kept in a private group that doesn’t let [App name] open it.` |
  | `version` | `It’s kept in a private group on a server [App name] can’t read yet.` |
  | `unknown-host` | `It’s kept in a group on a server [App name] doesn’t know.` |
  | `signin` | `It’s kept in a private group. Sign in again to open it.` |
  | `signedout` | `It’s kept in a private group, which only its members can open once signed in.` |
  | `missing` | `It isn’t in the group any more. Its owner may have deleted it.` (outside a group: `It isn’t in the private space any more. …`) |
  | `partial` (the read came back partial or truncated without it) | `It’s kept in a private group, and not all of it could be read. Try again later.` |
  | `error` and anything else | `It’s kept in a private group, and it couldn’t be read just now. Try again later.` |

  The spaces check that got no answer is `error` (didn't load, with Try
  again that checks again), never `unsupported`.

### 9.3 The page

- `SolidHero` in its colour: eyebrow `Someone else's tracker` (signed out,
  §9.4's), glyph, the name (`Untitled`) as `h1`, its description. Back row
  actions (signed in only): the sync words (phone) and, unless it is yours,
  a `MoreMenu(label: "More: report {name} or block {person}")` (`More:
  block {person}` when it can't be reported) with `Report this tracker`
  (the report sheet, moderation port file) and `Block {person}` (block
  icon; the block flow with Undo).
- Panel: a list `About this tracker`: `What it tracks` (`Yes or no`, `A
  count`, `An amount`, `A rating`, `A timer`, `Notes`, `Rows of fields`,
  `Games and matches`, `Steps`); `Goal` (`goalRowWords`); in a space `Who
  can see it`, its value `SpacesView.trackerVisibility(.space, group:)`: `A
  private group` in a group (either kind), `Open to anyone` in a hosted
  group its admins opened to anyone (the group's row says so), `A private
  space` otherwise; the group's name as subtitle; it opens the group page
  when the spaces store has a row for it; `Whose it is` `See their profile`
  → their profile.
- In a space: `PrivacyNote(kind: .space(notEncrypted:))` led, in a group, by
  `SpacesView.groupPrivacyLead(row ?? { kind })` (`ownGroupLead`, or for a
  hosted group `hostedLead`, `hostedOpen` once opened), else (someone's own
  space) `Only the group’s members can ask for it.`
- **You track it already** (one of your trackers names this one as its
  `value.source.uri`): no line, and a secondary `Tracking it` (check icon,
  label `Tracking it. Open your copy of {name}`) that opens your copy;
  never a second copy.
- Otherwise, when a copy is allowed (public; or in a group you can write to,
  `SpaceStore.writableGroups`, whose space type declares the tracker's
  collection, `spaceAcceptsCollection(type, nsid)`) and you are signed in: the line `Track this too
  makes your own copy: the same setup, none of their entries.` (`… your own
  copy in this group: …` in a space) and the primary `Track this too`.
  Until the store's lists of your own records are known
  (`OwnRecords.state(store, online:)`, 05 §2.5.8; a failed first load holds
  none, so no copy in them proves nothing) it holds, with the words 13
  §2.12 shares (`TRACK_TOO_WAITS`, `screens/friends/trackToo.js`):
  - `.wait`: the button busy, busy label `Loading your trackers`, the line
    unchanged;
  - `.failed`: the line becomes `Couldn’t load your trackers, so whether you
    track this already isn’t known.` and the button stays focusable but
    inert (with that hint);
  - `.offline`: the line becomes `Your trackers load when you’re back
    online, and then you can track this too.`, the button inert the same
    way;
  - a press while it is held (`.failed`, `.offline`) toasts that line
    (info) and copies nothing; while `.wait` the busy button takes no press
    (the web's busy `Button` ignores it), so `Your trackers are still
    loading.` is never toasted from this page (only `TrackThisToo.copy`
    toasts it, 13 §2.12).
- Once they are known (`.known`), `Track this too` (busy `Copying`) →
  `store.copyTracker(substrate, foreignCopy(value), source: {uri, did},
  space: space ?? nil, visibility: space ? nil : defaultVisibility)`
  (`foreignCopy` drops `share`, `engagement`, step links and done); toast
  `{name} is in your trackers now.` (success, 3 s), its id kept for the new
  page (§7.10 the made toast); then open the copy.

### 9.4 Signed out: the public page (D-22; 00 §8 I-3; `Tracker.jsx#PublicTracker`)

A visitor with a shared link reads any tracker, the owner's own included,
as this page, read only, inside file 11 §2.15's `PublicShell` and its bar
(Create an account, Sign in, both returning here). `…/history` draws the
same page. The store is never asked; nothing here writes.

- **While a handle in the link resolves**: `TrackerSkeleton(remote: true)`.
  **A handle that didn't resolve**: §7.1's Unresolved cards, with one
  difference: when no account has the handle, the way on is `What is [App
  name]?` (secondary sm → the landing; `[App name]` is `AppWords.name`,
  00 §8 I-2), left out where the back slot already is that link (a phone,
  opened cold, no owner profile to go back to). Offline and failed are as
  §7.1 (Try again resolves again).
- **The page**: §9.2's states and §9.3's page, with:
  - the eyebrow names whose it is: `{person}’s tracker` (`Mira Okafor’s
    tracker`, `@mira.bsky.social’s tracker` without a display name;
    `{person}` as `personWords`), and `Tracker` until the owner's profile
    answers (03's `getProfiles`, which never throws);
  - no sync words, no `MoreMenu`, no block dialogs, no `Track this too`,
    no `Tracking it` and no line about copying;
  - the rows as signed in (`What it tracks`, `Goal`, `Whose it is`);
  - no block applies (no viewer: the blocked-by read is known at once);
  - a tracker in a space can't be read without a session: §9.2's `.gone`
    card, `This tracker can’t be shown` / `It’s kept in a private group,
    which only its members can open once signed in.` (`signedout`; `It’s
    kept in a group, …` in an Open Social group, by the group's kind).
- **Back** (file 11 §2.15's `PublicBack`): the parent is `{ path:
  profilePath(owner), label: "Profile" }` (the link's actor while the handle
  resolves), so pushed, it pops, and opened cold the stack is built as
  `[owner's profile, tracker]` and Back pops to the profile; with no account
  behind the handle, no parent, and on a phone the back slot is `What is
  [App name]?` (iPad: none; the banner's brand goes there).
- **Which addresses**: `publicPageOf` covers the plain permalink and
  `…/history` only; a `…/log` or `…/edit[/…]` address shows the sign-in,
  returning there (file 11 §2.2).
- **Failed reads**: the offline and failed cards may use file 11 §2.10's
  `LoadRetry` with the page's own read as its `retry` (signed out the store
  never starts, so there is no `store.refresh()` to run), or §7.10's
  `TryAgainButton(onRetry:)`.
- **Window title** (iPad scenes): `{name} · [App name]`, `Tracker · [App
  name]` until the tracker shows.

---

## 10. A tracker's settings (`TrackerSettings.jsx`, `settings/*`; `useTrackerSettings`, `useTrackerSettingsPreview`, `useTrackerSettingsReveal`, `utils/trackerForm.js`, `utils/trackerSettings.js`)

Everything settable at create is editable here (P4.5), as sections of rows
over **one draft with one Save** that writes only what changed. What is
fixed once you log says why. Not drawn; built from D8 to D10 and the rows.

### 10.1 Entry, route, title

- `AppRoute.trackerSettings(uri:, section:)`, pushed from the page's
  `Edit`, the inspector's `Edit`, any about row (`Goal`, `Who can see it`,
  `Finish by`, `Counts`), a row's context menu, the deep links `…/edit` and
  `…/edit/:section`.
- `section` ∈ `details`, `input`, `goal`, `checkins`, `sharing`,
  `connection`, `more` (anything else = the whole page). The whole page is
  titled `Settings`, back to the tracker (its name); one section is titled
  by its section (`Details`, `How you log it` (`Steps` for a project),
  `Goal`, `Check-ins`, `Sharing`, `From another app`, `More`) with the
  tracker's name as the kicker and `Settings` as the way back; a lone
  section draws no section heading of its own (the page title names it).
  Once the tracker is known, VoiceOver hears the title with the name, as
  one label over the drawn word: `Settings, Run`, `Goal, Run`.
- `…/edit` and `…/edit/<section>` of one tracker share **one draft**: moving
  between them never asks to save. Natively: keep the
  `TrackerSettingsModel` on the stack entry of the whole page and pass it to
  the pushed section view (or hold it in a per-URI cache in `AppRouter`), so
  pushing a section keeps the draft.

### 10.2 States

In order (the same reading as the page, §7.1; `Your trackers` is a
secondary sm button → Trackers):

- A handle in the link that didn't resolve: offline
  `MissingRecordView(why: .offline, title: "These settings need a
  connection", live)` / `They open once you’re back online.`; no answer
  `MissingRecordView(why: .failed, title: "These settings didn’t load",
  live, onRetry: resolve again)`; no such account `MissingRecordView(why:
  .gone, title: "No account has that handle", live)` / `The link may be
  mistyped, or the handle may have changed.` with `Your trackers`.
- Yours, its put refused for good (`store.wasRefused(uri)`):
  `MissingRecordView(why: .refused, title: "This tracker wasn’t saved")` /
  `The server refused it, so it isn’t in your account. Make it again.` with
  `New tracker`; `.claimRefused(uri, active: true)` and the made toast
  dismissed, as §7.1.
- Loading (a handle still resolving, the store `idle` or `loading`, or
  `missingState == .wait` for one of yours): `Loading` labelled `Loading
  the settings`, six skeleton lines.
- Yours, `missingState == .offline`: `MissingRecordView(why: .offline,
  title: "This tracker isn’t on this device yet")` / `Its settings need a
  connection to load. They open once you’re back online.` with `Your
  trackers`.
- Yours, `missingState == .failed`: `MissingRecordView(why: .failed, title:
  "These settings didn’t load")` (its own line and Try again).
- Yours, `missingState == .gone` and its link names a space this session
  doesn't read: §7.1's `OwnSpaceRecordView`, with `Your trackers` as the way
  on (never "not here").
- Not here: `EmptyState(icon: .alert, title: "These settings aren’t
  here")`, message `This tracker isn’t in your account any more. It may have
  been deleted, here or on another device.` (yours) or `Only your own
  trackers have settings, and this one isn’t yours.`, with `Your trackers`.

While it shows a failed first load for one of yours (`status == .error`)
the view holds `.loadErrorCard(active: true)`. Signed out, these routes
show the sign-in (§1.2).

**Its group closed to you** (`SpacesView.closedLockOf(tracker)` non-nil):
the page shows as usual, but nothing in it writes. Save stays in reach
(`aria-disabled`, not `.disabled`), described by the lock line shown above
it in the foot in place of a blocker line, and a press toasts the line
(info) and writes nothing. From another app's Connect, Bring in past
history and Disconnect do the same, the line under them (§10.9). More's
Duplicate and Archive do the same, the line above them; Export only reads,
and Delete still works: it tidies your own copy, which the store lets
through into a closed group (§10.10).

### 10.3 Layout

- Phone: one column (a `ScrollView` of sections, 32 pt apart = `--s-8`,
  at most 640 pt wide; not a grouped `Form`, to keep Concept D's rows and
  fields), labelled `Settings for {name}` (`this tracker` when nameless).
  The rail is not shown.
- iPad: `PageColumns`: the sections (main) and a rail titled `How it will
  look` with the live preview (§11.6, `always`, `live`: the tracker as Save
  would leave it, over its own entries).
- Both: at the top of the main column a `LoadNoticeView` (§7.10) with the
  stale words `These settings may be out of date.` (only after a refresh
  that failed, as the page's, §7.2).
- **The Save bar**, only while something is unsaved: pinned at the bottom
  (`.safeAreaInset(edge: .bottom)`, `page` background, hairline on top; on
  a phone above the tab bar), holding the blocker line when Save can't run
  (13/18 at 600 `ink3`, centred, announced) and a row: `Discard`
  (secondary; inert while saving) and `Save changes` (primary full, busy
  `Saving`, disabled with a blocker). Hardware ⌘S saves.
- Focusing a choice card or checkbox by keyboard scrolls the whole card
  clear of the bars (`useTrackerSettingsReveal`): natively, `scrollTo(id,
  anchor:)` the card on `@FocusState` change; VoiceOver focus needs nothing.

### 10.4 Details (`DetailsSection`, `DetailsFields.jsx`)

In order:

1. `ConceptField(label: "Name", maxLength: 100, placeholder:)`; the
   placeholder by kind (`namePlaceholder`): `Floss` (yes or no), `Water`
   (count), `Run` (amount), `Mood` (rating), `Reading` (timer), `Garden log`
   (a line), `Journal` (a page), `Workout` (pick a word), `Strength` (form),
   `Darts` (game), `Kitchen reno` (project), else `Tracker`; from another
   app the source's name (`Bluesky posts`, the NSID's last part
   capitalised, else `Posts`).
2. `ConceptField(label: "What the check-in asks", maxLength: 120,
   placeholder: questionFor(shape))` (the question the check-in words from
   the name, file 11 §4.4). Absent for a tracker that logs itself, and for
   one in a space (check-ins are public records, so none can ask about it;
   `DetailsFields.jsx#PromptField`'s `inSpace`, passed by the settings'
   Details and New tracker's Details step).
3. `ConceptTextArea(label: "Description", note: "optional", rows: 2,
   maxLength: 1000)`.
4. `Colour`: `Swatches` (seven labels, grey when none; surface `page` on a
   phone, `canvas` on iPad).
5. `Emoji` (note `optional`, settings and one page only): a `PickGroup` of
   four columns: `None`, then up to seven emoji suggested from the name
   (`EmojiSearch.suggest(name, 7)`), the current one first if not
   suggested; hidden when nothing is suggested.
6. `Folders` (`FolderChoice`): with folders (same repo, not group
   descriptors), a checkbox list legend `Folders` (`A folder` when
   nameless) and `ConceptField(label: "New folder", note: "optional",
   maxLength: 100)` (Return never submits); with none, just the field
   (placeholder `Body`); in a space: `Folders are public records, so a
   tracker in {place} isn’t filed in one.`, `{place}` where it is,
   `Groups.spacePlace` (06): `your private space`, `a private group` (a
   group this app made) or `a group` (an Open Social group); the settings
   pass the tracker's space, New tracker the place picked, and with none
   the words true of each place, `a private space or a private group`
   (`WhoFields.jsx#FolderChoice`).

### 10.5 How you log it (`InputSection`, `InputFields.jsx`, the editors)

1. **How it's logged** (`HowLogged`; not for a project; not shown in New
   tracker's one page):
   - an unconnected number tracker with nothing logged:
     `SelectMenu(label: "Logged as", lead: "Logged as", look: .outline)`
     with `Yes or no`, `A count`, `An amount`, `A rating`;
     changing it drops the goal (rating seeds 1 to 5; anything but an amount
     resets the precision to whole numbers);
   - otherwise a read-only row `How it's logged` · `{Yes or no|A count|An
     amount|A rating|Time spent|A line|A page|Pick a word|A form|A game|
     Counted from another app}` with, when connected, the lock line
     `Disconnect it under From another app to log it by hand.`, or, when
     logged, `Fixed once you log: 1 entry already uses it. Duplicate the
     tracker to start fresh.` / `Fixed once you log: {n} entries already use
     it. Duplicate the tracker to start fresh.`, without its last sentence
     where Duplicate makes no copy (`TrackerSettings.lockNote(count,
     canCopy:)`, 05; the page passes `canCopy` = no `duplicateLockOf(tracker,
     spaces)`, More's test over 06's `copyLockOf`: a group closed to you, or
     an Open Social group `writableGroups` doesn't offer; wave 6e L3,
     `a1a2ca3`; the one-entry verb, final sweep S4) (lock icon 14, 13/18 at
     600 `ink3`).
2. **Unit and precision** (`UnitPrecision`; amount, count, from another
   app): `ConceptField(label: "Unit", maxLength: 16, placeholder: "km"
   (amount) / "glasses" (count) / the source's plural (another app))`
   beside, for an amount (or a connected total), `PrecisionField`:
   `Segmented(kind: .radio)` labelled `How precise` with the note `fixed
   once you log`, items `5` · `5.2` · `5.25` (a stored precision over 2
   adds its own, e.g. `5.250`); once logged the other items are disabled.
   Changing precision rescales a goal (`setPrecision`). For a count: `Each
   tap adds`, a `ConceptStepper` 1 to 100.
3. **Quick picks** (`PicksEditor`; amount and count): label `Quick picks`;
   chips `{5 km}` each with a remove button `Remove {5 km}`; `+ Add` (outline
   sm, label `Add a quick pick`) opens `ConceptField(label: "New quick
   pick", .decimalPad, unit)` with trailing `Done` and `+ Add`; Return
   adds, Esc closes. Errors: `Use a number, like 5.`, `{5} is already a
   quick pick.` Sorted ascending, at most 12 (the add button goes at 12).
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
   - form: `FieldsEditor` (§10.5.3).
   - project: `StepsEditor` (§10.5.4) and `ConceptField(label: "Finish by",
     note: "optional", type: date)` → a native `DatePicker(…,
     displayedComponents: .date).datePickerStyle(.compact)` behind an
     optional binding, with a clear button (`DatePicker` has no "none"
     state, so `nil` is a separate `Not set` row/button).
   - game: `GameEditor` (§10.5.5).
   - from another app: New tracker only (`ConnectionDraftFields`, §10.9);
     in settings it is its own section.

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
  `{name} is there already.`, `Up to 40 characters.`; `Move {name} up`,
  `Move {name} down` (inert at the ends), `Remove {name}` (bare close),
  where `{name}` is the typed name or `Category {n}`. A move keeps focus on
  its button and announces `{name} moved to {i} of {n}.` (polite).
  The field takes up to 60 characters (40 + 20) so the `Up to 40
  characters.` error can show; Save cleans the list (`cleanCategories`:
  trimmed, clamped to 40 graphemes / 80 UTF-8 bytes, no blanks, no
  repeats, at most 64). Return on the last non-blank row adds the next.
  Remove → toast `Removed {name}` (info, 6 s) with `Undo` (puts it back at
  its index unless one of that name is back), only for a non-blank row (a
  blank row goes silently).
- `+ Add a category` (outline sm) while fewer than 64, else `That's 64, the
  most a tracker holds.`
- Stable row identity while typing (`useStableRowIds` → give each row a
  `UUID` held beside the string). Native: a `List` in edit mode with
  `.onMove`/`.onDelete` plus the per-row accessibility actions.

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
    read row `Type` · `{Number}` and the lock `Type and precision are fixed
    once you log` (`… once you play` for a score; `Fixed once you log` for
    a type without precision);
  - number: `Unit` (max 16; placeholder `kg` for weight/load/lift, `km` for
    distance, `kcal` for calories, `points` for a score) and `How precise`;
    duration: `How precise`;
  - rating: `From` / `To` steppers (`Lowest` 0 to 9, `Highest` up to 10);
  - choice: `WordsEditor(label: "Choices", addLabel: "Add a choice",
    placeholder: Squat, Bench, Deadlift, Row)`;
  - checkbox `Required` / `A row can't be logged without it.`
- `+ Add a column` / `+ Add a score` (outline sm) while under 32.
- **Totals** (forms only): label `Totals`; the note `Add a number column to
  work out a total, like sets times reps.` or `Worked out for each row from
  the number columns: {sets, reps, weight}.`; each total a card (`{name}` /
  `Total {n}`, `Remove`): `Name` (max 40, placeholder `Volume`) and `Worked
  out as` (max 200, placeholder `{key1} * {key2}` or `sets * reps`,
  monospaced-free, no autocorrect) with the error `Use the number columns
  with + - * /, like {sets * reps * weight}.` while it doesn't parse
  (`RollupParser.isValid`); `+ Add a total` only while there is at least
  one number column and fewer than 16 totals.

#### 10.5.4 `StepsEditor` (a project's steps as a draft)

Ordered list labelled `Steps`: per step `ConceptField(label: "Step {n}",
maxLength: 200, placeholder: "Plan it" (first) / "Next step", hint: its
line)` where the line is the linked line (`Linked to Run · 14.1 of 20 km`,
`Linked to another tracker`) or `Done`; `Move {name} up/down` (`{name}` is
the title or `Step {n}`; a move keeps focus on its button and announces
`{name} moved to {i} of {n}.`, polite); a `MoreMenu
(label: "More for {name}")`: `Link to a tracker` / `Change the link`,
`Unlink it` (linked), separated `Remove` (toast `Removed {title}` / `Removed
the step`, Undo). Return on the last named step adds one. Then `+ Add a
step` (outline sm) and, when a tracker has a goal, `Add a step linked to a
tracker` (text, plug) → `LinkStepSheet` (§8.3); linking a blank step names
it from the goal (`Run 20 km a week`). At 100: `That's 100 steps, the most
a project holds.` Save merges with `mergeMilestones` (a stored step keeps
done, doneAt, link, weight and due date; a new blank step is dropped; a
relink drops done; nameless saved steps read `Milestone`).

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
  nothing to bind).
- **Streak**: `ConceptStepper(label: "How many times", 1…99, unit:
  "time"/"times", less: "1 time fewer", more: "1 time more")` and
  `Segmented(label: "Every")` `a day` · `a week` · `a month`.
- **Reach**: a form's `SelectMenu(label: "What it measures", lead:
  "Measures")` (`Row count`, each number column, each total; `Choose one`
  while unbound); the amount: time as two steppers `Hours` (0 to 168, unit
  `h`, `1 hour less`/`1 hour more`) and `Minutes` (0 to 55 by 5, unit `m`,
  `5 minutes less`/`5 minutes more`), else `ConceptStepper(label: "The amount
  to reach", step: 1 or 0.5, unit, nudge labels "{1 km} less"/"{1 km} more"
  with the unit singular for one)`; a count's unit is `entries`, `rows` or
  `games`. Then for a sum `Segmented(label: "Over")` `a day` · `a week` · `a
  month` · `in all` (time has no `in all`); for an average
  `Segmented(label: "Averaged over")` `each week` · `each month`; and, when
  the input allows several, `Segmented(label: "Counting")` `in total` · `on
  average` · `latest one`. The pace line `That is {2.9 km} a day.` under a
  periodic sum.
- **Range**: binding; `From` (`The lowest`) and `To` (`The highest`)
  steppers (step 0.5 with decimals, else 1; a rating's bounds).
- **Limit**: binding; `The most` (as the amount); `Each`: `a day` · `a
  week` · `a month`.
- `GoalFormModel` (port of `useGoalForm`): every edit emits a **complete**
  `#goal`; the form re-initialises only when the kind, the binding or the
  scale changes; its first emit after mount is a normalisation, not an edit
  (settings take it as the baseline so opening the page is never "unsaved").
- Under the section in settings, how the stored goal has gone
  (`goalPeriods(t, entries, goal, 4)`), not after the goal changed and not
  for an all-time total: `Met {3} of the last {4} {weeks}.`, or `Met
  today.` / `Not met yesterday.` / `Met this week.` / `Not met last week.`
  (this/last day, week, month, year).

### 10.7 Check-ins (`CheckinsSection`, `WhoFields#CheckinChoice`)

`SectionBlock(title: "Check-ins")` with the legend `Ask me in`. On the whole
page a connected tracker has no Check-ins section (From another app says
why); its own `…/edit/checkins` still answers.

- Blocked (shown instead of choices): in a space
  `CheckinSetup.spaceCheckinsWords(tracker.space)` (04 §2.4.5), by where it
  is: `Check-ins are public records, so a tracker in {your private space |
  a private group | a group} can’t be in one. Log it yourself from
  Trackers.` (`TrackerSettings.jsx`); connected `It logs itself from another app, so a check-in has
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

In a space (`SpaceVisibility(label:, space:)`): a read row `Who can see it`
· `{word}: {label}` (`{word}` alone when there is no label), `{word}` =
`SpacesView.trackerVisibility(.space, row)`: `A private space` (your own),
`A private group` (a group, either kind), `Open to anyone` (a hosted group
its admins opened); `{label}` the group's name or `Just you`. Then
`PrivacyNote(kind: .space(notEncrypted:))` led, in a group, by
`groupPrivacyLead(row)` followed by ` It can’t be moved out.`, and for your
own space by `It can’t be moved out.` alone; then the note `It never posts
to Bluesky, and it can’t be liked or replied to, so nothing here leaves
{the group | your private space}.` (`the group` in a group of either kind,
`SharingSection.jsx`). Nothing else.

Otherwise:

1. **Who can see it** (`VisibilityChoice`, no Default badge here): radio
   `ChoiceCard`s `Public` / `On your profile and in the feed. Like a Bluesky
   post, anyone can read it.` and `Off your profile` / `Kept out of the feed
   and off your profile. Still public data, like an unlisted link.` The note
   `What you logged before keeps the visibility it was logged with.`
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
· `Brought in {12 Oct}` / `Not brought in`. Then the note `It logs itself,
so there’s nothing to log by hand. It catches up each time you open the
app.` (+ ` Bringing in past history needs a connection, and you're
offline.`); when its last forward sync couldn't count (the store's
`connectionNote(for: uri)`, this launch only, cleared by a sync that counted,
a disconnect or a delete; `connectionNoteWords(note, connection).settings`):
`uncounted` (a distinct count whose read the 40-page cap cut) → `There are
too many {posts} to tell which values are new, so nothing new is counted.
Counting how many {posts} there are would work, but it counts every
{post}, not just new values.`; `undated` (the day comes from another field
and the read was cut) → `There are too many {posts} to read them all, and
each one’s day comes from another field, so nothing new is counted. Leaving
“The date it counts on” blank would work.` (`{posts}`/`{post}` the source's
plural and singular, `sourceOf(collection)`); then, in a group closed to
you, the lock line (§10.2); and the actions `Change it`, `Bring in past
history` (busy `Bringing in past history`, disabled offline;
`backfillWithFeedback`) and `Disconnect` (each held in a closed group: in
reach, hint the line, a press toasts it) → a confirm sheet: title `Disconnect {name}?`, description
`What it has counted stays. From now on you log it by hand.`, foot `Keep it
connected` and `Disconnect` → `disconnectTracker`, toast `Disconnected.
What it counted stays.`

**Editing** (`ConnectionFields`, also New tracker's "From another app"):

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
     failed (an error line: alert icon, ink, announced): `Couldn't list
     what's in your account. Type a collection name, or try again.` + `Try
     again`; empty: `Nothing from another app is in
     your account yet. If you use one, type its collection name.`; a
     search with no match: `Nothing matches. Type its collection name
     instead.`;
   - the choices (`sourceChoices`: the apps we know first, then the rest by
     NSID; never this app's own or one-per-account records): `Bluesky posts`
     / `Each post you write`, `teal.fm plays` / `Each song you play`,
     `Bluesky likes` / `Each post you like`, `Bluesky reposts` / `Each post
     you repost`, `Bluesky follows` / `Each account you follow`, else the
     NSID with `From {domain}`; icons bubble, play, heart, share, people,
     else plug; six shown, then `Show all {n}`; once one is chosen by tap
     the list folds to it with `Choose another`;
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
   field it reads", placeholder: "duration" | "artistName" | "langs", hint:
   "A dot path for a field inside, like embed.external.uri.")` (error
   `Choose the field it reads`) and **Suggest fields** (secondary sm,
   search icon, busy `Reading a few {posts}`, disabled offline with `Needs a
   connection`; failed, an error line with the alert icon: `Couldn't read
   your {posts}. Try again.`); once read,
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
     online.`; failed: an error line with the alert icon (announced),
     `Couldn't read your {posts}.`, + `Try again`;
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
   the new way from now on.`; a blocked save toasts `{reason}.`. A save the
   store refuses (`updateTracker` or `connectTracker` returning
   `OkResult.refusal == .closedGroup`: the group is closed to you, and the
   store has already said so) writes nothing more, toasts nothing else and
   leaves the form as it was (`useConnectionEditor.js:183-187`).

Leaving with an unsaved connection edit asks (`Leave without saving the
connection?`, `Your change to what {name} counts isn't saved yet.`, `Keep
editing` / `Leave`), even for a move to another section (the connection
form keeps its draft only while on screen).

### 10.10 More (`MoreSection.jsx`)

- **Its group closed to you** (`lock`): the lock line first, above the
  buttons; Duplicate and Archive stay in reach but write nothing (hint the
  line, a press toasts it, info); Export and Delete work as usual.
- `Duplicate` (secondary sm, busy `Copying`) →
  `store.copyTracker(substrate, {…value, name: copyName(name)}, source: nil,
  space: spaceOf(t))` (`{name} copy`, the name held to 95 graphemes); toast
  `Made {Run copy}.`, its id kept for the copy's page (§7.10 the made
  toast); then replace this page with the copy's page. A copy is made where
  its tracker is (the leak rule), so `duplicateLockOf(tracker, spaces)`
  (`MoreSection.jsx#duplicateLockOf`, a view-model helper here) holds it:
  `SpacesView.copyLockOf(tracker, group: row, writable:, gate:, covered:)`
  with `row` the group's `SpaceStore.groupRow(for:)`, `writable` true unless
  the tracker is in an Open Social group `SpaceStore.writableGroups` doesn't
  list, and, for an Open Social group, `SpaceStore.groupOfferWhy(space)`'s
  `gate` and `covered`, as the store's `createTracker` asks before it makes
  the copy. It holds in a group closed to you (the lock above), or in an
  Open Social group that takes no new tracker, with the copy form of the
  store's refusal under Duplicate and Archive (Archive only edits what is
  there, so it stays live there): its admins opened it to anyone (`Its group
  is open to anyone, so a copy can’t go in it.`, `OPEN_GROUP_COPY`), it
  hasn't added the app (`Its group hasn’t added [App name] yet, so a copy
  can’t go in it.`), its row hasn't come in (`Its group hasn’t loaded, so a
  copy can’t go in it.`), private spaces don't work here (`Groups aren’t
  available here yet, so a copy can’t go in its group.`; a sign-in from
  before they were on, `Your sign-in doesn’t cover groups yet, so a copy
  can’t go in its group. Sign out and back in to use them.`; no answer from
  the check, `Couldn’t check whether groups work here, so a copy can’t go in
  its group.`), or this sign-in doesn't cover groups on a group host (`Your
  sign-in doesn’t cover groups on other servers, so a copy can’t go in its
  group.`; 06 §2.8 `newTrackerGroupWords`, final sweep S3 and S7). Held, a
  press toasts that line (info) and copies nothing.
- `Archive` / `Unarchive` → `store.toggleArchive(t)`; toast `{name} is
  archived. Its history stays.` / `{name} is back in your trackers.`;
  archived adds `Archived: kept with its history, out of your lists and
  check-ins, and nothing can be logged until it is back.`
- `Export CSV`, `Export JSON` (disabled when nothing to export) with `A file
  of its {n} entr{y|ies}, saved to this device.` / `Nothing logged yet, so
  nothing to export.` (project: `A file of its {n} step(s), saved to this
  device.` / `No steps yet, so nothing to export.`). Natively: build the
  file with TrackerKit `ExportData` and offer it through `ShareLink` /
  `.fileExporter` (Save to Files, AirDrop).
- `Delete {name}` (secondary sm) → sheet `Delete {name}?`, description
  `This deletes {name} and its {n} entr{y|ies} from your account. It can't be
  undone.` / `This deletes {name} from your account. It can't be undone.`,
  foot `Keep it` and `Delete` (destructive). On Delete: leave first (pop to
  Trackers; nothing is left to save), then `store.deleteTracker(t)`; toast
  `Deleted {name}.` or (error) `Couldn't delete {name}. Try again.`

### 10.11 Save, removal and leaving (`TrackerSettings.jsx`)

- Save (`TrackerSettingsModel.save`, port of `useTrackerSettings`): its
  group closed to you toasts the lock line (§10.2) and writes nothing; a
  blocker toasts `{blocker}.` and writes nothing. A save that would remove
  stored columns or totals first asks: sheet `Remove {Sets and the Volume
  total}?`, description `What was logged in them stays in your entries, but
  it won't show anywhere.`, foot `Keep them` / `Remove and save`. Then, in
  one go: one `updateTracker` with `settingsPatch` (only what changed;
  locked keys held; a counter's guardrails kept; never a blank name) plus
  the goal, visibility, engagement (`engagementToSave`), share (off when
  disabled) and merged milestones; then each check-in membership flip, each
  folder flip (`toggleFolderMember`) and a new folder (`createFolder(name:,
  members: [uri])`); reload the draft from the store; toast `Saved`.
  `updateTracker` refused (`ok == false`: its group closed to you, …): the
  store's toast says why, nothing else is written, the edit stays in the
  form and `save()` answers false. The check-in, folder and new-folder
  writes are separate: one refused (a check-in that can't ask for it, a
  folder that can't take it) isn't a whole save, so the toast is then
  `Saved, but some changes didn’t go through.` (error), and the form, read
  again from the store, shows what didn't go through as it was; nothing is
  left unsaved either way, so a Save on the way out still leaves.
- **The stored tracker changing under the page** (a write the server
  refused and the store reverted, another device's edit, a resync): while
  nothing is unsaved and no save runs, the draft follows. A new object with
  the same stored value (`sameValue` over `value` and the space) only moves
  the baseline; a real change reads the draft again through
  `TrackerForm.keepRowIds(shown, draftFromTracker(t))` (05 §2.3.22), so the
  dataset and game column rows it already showed keep their identity and
  VoiceOver or keyboard focus stays where it was. When that read brings a
  different goal (`goalEquals`), the goal form starts over (the web remounts
  it on `goalKey`; natively give `GoalFields` an `.id(goalKey)`), since it
  holds its own figures. An unsaved edit is never overwritten: the page
  reads the change once nothing is unsaved again (after Save or Discard).
- Blockers (`settingsBlocker`): `Name it to save`; `Name every column that
  holds data`; `Name your column to save`, `Add a column to save`, `Name
  your score column to save`, `Add a score column to save`; `Make the top of
  the range higher than the bottom`; `Fix how {Volume|the total} is worked
  out, or remove it`; `Choose what the goal measures`; a connection's reason
  `… to save`.
- **Leaving with unsaved changes** (back, a deep link, the app's movers;
  not a move between `…/edit` and `…/edit/<section>`): a sheet `Save your
  changes?`, description `Your changes to {name} aren't saved yet.`
  (`… Saving removes {parts}.`; or, when Save is blocked, `Your changes to
  {name} can't be saved as they are: {blocker, lower-cased first letter}.`),
  close label `Keep editing`, foot `Discard` (leave without saving) and
  `Save` (disabled when blocked; leaves once saved). Natively:
  `.navigationBarBackButtonHidden(dirty)` with a custom back item that runs
  the question (the swipe-back gesture is off while hidden), and
  `AppRouter` asks the screen's `canLeave()` before a programmatic move. A
  tab switch keeps the page (and its draft) alive, so it needs no question.
  Duplicate and Delete set the bypass first.

---

## 11. New tracker (D7 to D10, DD4, DD4-phone, one page; `screens/create/*`; `useCreateTracker`, `useTrackerDraft`, `utils/trackerForm.js`, `utils/trackerDraft.js`)

### 11.1 Entry

`FlowRoute.newTracker(step: .kind, kind: nil | .auto, startIn: nil |
.personal)` presented as a `fullScreenCover` (file 11 §2.5 `FocusScreen`):
from Trackers' `+ New`, the iPad sidebar's `New tracker` (`N`), the empty
Trackers state, `New tracker from another app` in a tracker's settings
(`kind: .auto`, From another app already chosen), Settings → Private spaces
"Just you" (`startIn: .personal`: who can see it starts on your own private
space), the deep links `/trackers/new[/details|/goal|/who|/all][?kind=auto]
[?in=personal]`, and App Intents. A link to a later step with nothing chosen
starts at the first step still to do (`reachableStep`).

### 11.2 The frame

- **FocusBar**: phone: a close button (label `Cancel the new tracker`), a
  four-segment progress (label `New tracker progress`, value `Step {n} of
  4`), `{n} of 4`; iPad (DD4): `✕ Cancel` with an `Esc` hint · `New
  tracker` · `{n} of 4`. The one page shows no step count.
- **Phone**: the step's title (display 32/36 at 800; the screen's `h1`),
  the goal step's lede `Optional. You can change it any time.` (15/20 at
  500 `dim`), the step body (14 pt gaps), then a text button `Set everything
  on one page` (on the one page: `Go step by step`); the **flow foot**
  pinned at the bottom (padding 12/16/30, hairline on top): after a blocked
  press the reason (13/18 at 600 `dim`, centred; a status element that is
  always there and empty until then, so its words are announced when they
  arrive), then `Back`
  (secondary; not on the first step or the one page) and the primary (full,
  56 pt, busy `Creating`): `Next` (kind), `Next: goal` (details), `Next:
  when and who` (goal), `Create {name}` or `Create it` (who, one page); the
  primary's words stay on one line and truncate (its accessibility label
  keeps every word).
- **iPad (DD4)**: three columns in a 1280 pt measure: the **step list**
  (180 to 220 pt, sticky): each step `What kind`, `Details`, `Goal`, `When
  and who` with a state (done: a check; current: the ink-ringed card; to
  do: its number) and a value under it (done: `An amount`, `Run`, `20 km a
  week, in total` / `No goal`, `Off your profile` / `Public` / `A private
  space` (your own) / `A private group` (a group of either kind:
  `TrackerForm.stepValue('who', draft, visibility:, space: spaceKind)`,
  `spaceKind` `personal`, `own` or `hosted`, `NewTracker.jsx:180`, wave 6e,
  `a1a2ca3`); to do: `Optional`, `Check-in and
  sharing`), done steps are buttons
  that go back to them; then the one-page link (on the one page the step
  list is not drawn, only `Go step by step`). The **form** (360 to 520
  pt): title 36/42, the body, the foot under the form (`Back` outline, the
  primary with an `Enter` hint). The **preview** rail `How it will look`
  (300 to 360 pt, §11.6). Return in a field submits the step (Next/Create);
  Esc cancels.
- Steps replace one another (no stack inside the cover); the system has no
  back gesture inside a cover, so `Back` is the button. Each step is a page:
  after `Next`, `Back` or the one-page switch, VoiceOver focus moves to the
  new step's title (`AccessibilityFocusState`), not left on the control
  that moved on.
- **Leaving** once a kind is chosen (Cancel, Esc, swipe-down): a sheet
  `Leave without making {name}?` / `Leave without making it?`,
  description `What you've set up so far isn't kept.`, close label `Keep
  setting it up`, foot `Keep going` / `Leave`
  (`.interactiveDismissDisabled(hasDraft)` and the question on Cancel).
- A blocked press shows the reason and moves focus: with no kind chosen yet
  (the first step, or the one page), to the first kind card, and while a
  press is held for want of a kind the reason line describes the kind grid
  (`.accessibilityHint` on the grid); on details or the one page to the
  source group (from another app, nothing chosen), to the invalid
  connection field, else to `Name`.

### 11.3 Step 1, What kind (D7; `KindStep`, `KindGrid`)

- Title `What do you want to track?`
- `SearchField(label: "Search tracker ideas", placeholder: "Or search ideas:
  water, sleep, guitar")` (`/` focuses it with a hardware keyboard); Return
  starts the first idea. From two characters: an announced count `{n}
  idea(s)` / `No ideas match`, and a section headed `Ideas` (or `No ideas
  match. Pick a kind below.`) listing up to six presets (`searchIdeas` over
  the onboarding presets: name starts with, a word starts with, contains,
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
  a journal`; `A form` / `Workouts, meals`; `A project` / `Steps to a finish
  line`; `A game` / `Darts, tennis, golf`; then across the width, outlined,
  `From another app` / `Logs itself from Bluesky posts or teal.fm plays`
  (plug). Each with its kind icon (file 10 §7). The chosen card: 2 pt ink
  ring and a filled check badge. Picking the same kind keeps the draft;
  another kind re-seeds its settings and drops a goal or connection
  (`pickKind`), keeping name, colour and question.
- Blocker: `Pick a kind to continue`.

### 11.4 Step 2, The details (D8, DD4; `DetailsStep`)

- Title `The details`.
- Phone only, unless no check-in can ask (a space, from another app): the
  live **check-in card preview** (group labelled `Preview of the check-in
  card`) with D8's `Preview` badge (§11.6).
- Then: `Name`, `What the check-in asks`, `Unit` + `How precise` (or `Each
  tap adds`), `Colour`, `Quick picks` (amount, count), the kind's own
  settings (§10.5 step 4; the yes/no `To do` / `To stop`, rating range and
  words, categories, note style and words, columns and totals, steps and
  finish date, the game editor). On a phone the swatches wrap to two rows
  at narrow widths (DD4-phone); D8 puts `Unit` and `How precise` side by
  side at 390 pt, DD4-phone stacks them: use `ViewThatFits`.
- From another app: the connection form first (§10.9, `ConnectionDraftFields`:
  choosing a source names the tracker and fills the unit until you type
  your own; `Bring in past history` is the draft's `connectionBackfill`),
  then `Name`, `Unit` (+ precision for a total), `Colour`.
- Blockers (`createBlocker`): from another app the connection's reason + `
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
  time.`, `GoalFields` (§10.6). Never blocks.
- Who: title `When, and who sees it`:
  1. `CheckinChoice` (§10.7, legend `Ask me in`; blocked in a space or from
     another app with the same sentences).
  2. `VisibilityChoice` (legend `Who can see it`): `Public`, `Off your
     profile` (the account default carries a `Default` badge: D-6, absent
     means Off your profile), and, where Spaces work, `A private space` /
     `Only you, or a group you pick. It can’t be moved out later. {not
     encrypted}` (with only your own space: `Only you. It can’t be moved out
     later. {not encrypted}`); the not-encrypted sentence stays on screen
     while a space is offered: in the card's words until it is chosen, then
     in the one privacy note under the choice. The places offered are
     `Just you`, then every group you can put data in
     (`SpaceStore.writableGroups`, both kinds: an app-made group you made or
     joined, a hosted group that added this app and keeps it private; never
     a closed group, nor a hosted group opened to anyone), each by its name
     (`labelsBySpace`, the row's name, else `A group`; an app-made group's
     name is read here when not known yet). With groups, choosing it opens
     `SelectMenu(label: "In which space", lead: "In")`; under it the
     `PrivacyNote(.space(notEncrypted:))` led by
     `SpacesView.spaceChoiceLead(picked)` (your own space: no lead, the card
     already says only you; a group its kind's lead, `ownGroupLead` or
     `hostedLead`). A choice that is no longer offered (a group that closed)
     reads as your own space.
  3. `EngagementChoice` (default marked; in a space
     `engagementSpaceReason(place)`: `A tracker in {place} can’t be liked or
     replied to.`). The who step's three lines (this one, the check-ins
     line and the folders note) name the same place, the one picked
     (`useCreateTracker`'s `place = spacePlace(spaceKind)`, `spaceKind`
     `personal`, `own` or `hosted`): the check-ins line is
     `spaceCheckinsWords(spaceKind)`.
  4. `FolderChoice` (§10.4 step 6).
- **One page** (`/trackers/new/all`, `OnePage`): title `Everything on one
  page`; sections `What it tracks` (the kind grid), and once a kind is
  chosen `Details` (with emoji and folders), `How you log it` (without "How
  it's logged"), `Goal` (not a project), `Check-ins`, `Who can see it`
  (visibility and who can like and reply). A yes or no gets its habit goal as
  soon as it is chosen here. Blocker with nothing chosen: `Pick what it
  tracks to continue`, which comes before any other blocker (a connection's
  reason, a name).

### 11.6 How it will look (`Preview.jsx`; `previewModel`, `autoPreviewTile`, `useTrackerSettingsPreview`)

The iPad rail (and the settings rail): heading `How it will look`.

- No kind yet: `Pick a kind to see it in a check-in, in your list and on
  your board.`
- Otherwise three captioned parts (`In the check-in`, `In your list`, `On
  your board`), drawn inert (`.allowsHitTesting(false)`,
  `.accessibilityHidden(true)`) and described by one sentence for VoiceOver:
  `{Name}. In the check-in it asks: {question} In your list: {subtitle}. On
  your board: {board}.` (`Your tracker` when unnamed):
  1. **The check-in card** (skipped when no check-in can ask): the label's
     solid, radius 28, padding 18/20: head (a 16 pt glyph in a circle, the
     name, `Preview` badge on D8), the question (the prompt or the worded
     stand-in), and the input by kind: an amount `0` at its precision
     (`0`, `0.0`, `0.00`) or a count `0`, + unit and up to two quick picks
     (`5 km`, `10 km`); yes/no `Yes` · `No, not today`; a rating its words
     (or numbers; at most 10); a timer `0:00` and `▸ Start`;
     a line `Write a line`; pick a word, a form, a game, a project their
     first items, else `Your words go here`, `Your columns go here`, `Your
     scores go here`, `Your steps go here`. In settings the card opens on
     tonight's figure (`cardValue`).
  2. **The list row** (`TrackerRow`): subtitle in settings the real
     `rowReading`, read as Trackers reads it (`previewReadings(t, entries,
     now:, ctx:, group:, noted:)`, `settings/previewReadings.js`: the
     group's row, so a hosted group opened to anyone reads `open to
     anyone`; `noted` = `previewNoted(note, stored, draft)`, the stored
     connection's note while the draft still reads and counts what the
     stored one does, none once it disconnects or counts something else); in New tracker from another app the preview's
     (`{2 posts} today · automatic`); else the goal line or `No goal yet` (a
     project: `{n} steps`, `{d} of {n} steps done`, `No steps yet`); the
     action `Done` (a toggle), `+{step}`, `Log`, `Rate`, `Start`, `Open`.
  3. **The board tile**: in settings the real `tileModel` through
     `notedTile(…, noted)` (the same `previewReadings`); from another app
     `autoPreviewTile` (value today, note `Today. {12 posts} in the last 7
     days` or `Today, its first day`, bars); else placeholders: yes/no `0`
     `days in a row` (empty day boxes); count `0` `{glasses} today` (a ring
     against the day's target, else bars); amount `0` at its precision
     (`0`, `0.0`, …) + `{km} this week`;
     from another app before a preview `Fills in once it’s made`; rating
     `–` `this week` (line); timer `0m` `this week`; notes `Nothing written
     yet`; form `0` `this week` (`No rows yet`); game `0` `played`; project
     `{d}` `of {n} steps` (step boxes), or with no steps yet no figure, no
     boxes and the note `No steps yet` (the board's own empty tile).

### 11.7 Create (`useCreateTracker.create`, `useTrackerDraft.submit`)

1. A blocker toasts it and stops.
2. In a space: the chosen group (still among the writable groups), else
   your personal space; with none yet,
   offline toasts (error) `You're offline. A private space is made the first
   time you use one, so try again when you're back.`, online
   `SpaceStore.ensurePersonalSpace()` (NET; its own failure toast).
3. Offline with `Bring in past history` ticked: the import is deferred.
4. `store.createTracker(substrate, buildFields(draft), space:)` with
   `visibility` only when chosen (else the account default is stamped, D-6).
   The store refuses a new tracker (and so a copy, and a challenge's clone)
   into an Open Social group that `SpaceStore.writableGroups` doesn't offer
   (opened to anyone, not added, a row not known yet, private spaces not
   working here, or a sign-in that doesn't cover `hostedGroup`), with the
   toast `Groups.newTrackerGroupWords(row, gate:, covered:)` over
   `SpaceStore.groupOfferWhy(space)` and nil, writing nothing
   (`trackerStore.js#refuseUnofferedGroup`, wave 6e L1 in `a1a2ca3`, its
   reasons widened by the final sweep's S3; 02 §2.21 lists the lines); New
   tracker never offers such a group, so the toast is a backstop. A tracker you already keep there stays writable.
   A connection then runs `backfillWithFeedback` (toast `Bringing in past
   history…`) or `refreshConnection`.
5. Not in a space: folder memberships and a new folder; check-ins that ask
   for it (`toggleCheckinTracker`, fire and forget; never for one that logs
   itself).
6. Toast `{name} is ready.` or `{name} is ready. Bring in the past from its
   settings once you're back online.` (its id kept for the new page, §7.10
   the made toast: if the server then refuses the tracker, its page says it
   wasn't saved and this toast goes); dismiss the cover and open the new
   tracker's page on the Trackers tab (replacing, so Back lands on
   Trackers). Haptic `.success`.

### 11.8 Accessibility

- One `h1` per step (the step title); the FocusBar's progress is a
  progress element with `Step {n} of 4`; the step list's current step has
  `.isSelected`, done steps are buttons named `{title}, {value}`.
- Kind cards are radio buttons (`.isSelected`), labelled `{title},
  {description}`.
- Steppers are adjustable (`.accessibilityAdjustableAction`) with their
  nudge labels as hints; segmented radios are pickers.
- Errors are announced; the foot's reason line is a status.

---

## 12. Native additions in this slice, hook points, known issues and open questions

### 12.1 Native additions (iOS idioms, no new copy unless quoted)

| Where | Addition |
|---|---|
| Trackers list | `.refreshable` (`store.refresh()`); `.searchable(text:isPresented:)` driven by the search button; row `.swipeActions` (the one-tap action; `Log` for toggles and counters) and `.contextMenu` (`Open {name}`, `Log`, `Edit`) with a tile preview |
| Board | tiles get `.contextMenu` (`Open {name}`, `Log`, `Edit`) and `.hoverEffect(.lift)` on iPad; the inspector is the native `.inspector` (a trailing column on iPad); Command-click a tile opens its page |
| Folders, Arrange, categories, steps | `List` edit mode with drag to reorder and swipe to delete, keeping the Move up / Move down buttons as accessibility actions with the same announcements |
| Tracker page | the solid hero under a transparent navigation bar; the foot as a bottom safe-area bar with the tab bar hidden; history rows swipe to `Delete` / `Edit`; month grid swipe and adjustable action; photo viewer paging with pinch to zoom |
| Timer | a Live Activity and Dynamic Island for the running clock, a Control Center control and a widget to Start / Stop (owned by the App Intents port file; they call `ClockActions`) |
| Game | the idle timer disabled while scoring (the web's wake lock) |
| Settings | ⌘S saves; `.navigationBarBackButtonHidden(dirty)` + the leave question; export through `ShareLink` / `.fileExporter` |
| New tracker | `fullScreenCover` with `.interactiveDismissDisabled(hasDraft)`; Return submits the step; ⌘. / Esc cancels |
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
- **App Intents, Shortcuts and Siri**: entity `TrackerEntity` (from
  `store.trackers`, live only) with queries by name; intents that mirror
  this slice's one-tap actions and use the same store calls and toast words
  as the result dialog: "Log {amount} to {tracker}" (`logNumber` with
  `presetWrite`'s sum-goal rule), "Mark {tracker} done" (`tapToggle`), "Add
  one to {tracker}" (`stepCounter`), "Start {timer}" (`ClockActions.start`,
  using `ArmedClock` when no timer is named) and "Stop the clock"
  (`ClockActions.stop`: `Logged 1h 06m of Reading`), "Add a note to
  {tracker}" (`addListEntry`), "Open {tracker}" (`openTracker`), "New
  tracker" (`openCreate`). Refusals reuse `refusalFor` (`{name} is
  archived. Unarchive it to log again.`, `{name} logs itself from {source},
  so there’s nothing to log by hand.`). `AppShortcutsProvider` phrases are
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
   the owner before changing the open ones): D6's foot `Log a run` vs the
   build's `Log {name}` ("Log Run") is **decided** for the build's words
   (owner, 2026-10-20, spec.md §5 `Button`); D6's month meta `47.6 km · 7
   runs` vs `47.6 km · 7 days`; D5 draws `Arrange` on the default board, the
   build offers it only on custom boards; D10's `Leave both off to log it
   yourself.` vs the build's `Not in a check-in` row; D4 shows `Grouped by
   check-in ⌄` on the phone and the build matches.
2. **Apostrophes**: since P6.18 the web curls most strings (`Your trackers
   didn’t load`, `This tracker isn’t on this device yet`), but some still
   use a straight `'` (`It's archived, so…`, `What you've set up so far
   isn't kept.`, `Someone else's tracker`, `That's 64, the most a tracker
   holds.`, `That's 100 steps, …`, the settings leave and delete sheets,
   and most connection lines, including the error `Couldn't list what's in
   your account. …`). Recommend normalising every user-visible string to
   `’` in the port; the check scripts compare text, so record the change.
3. **D-8 is decided** (owner, 2026-10-20; 00 §8 I-1): every space surface
   shows `SPACE_COPY.notEncrypted` verbatim from one constant, now `A space
   limits who can ask for the data. It isn’t encrypted: the server that
   hosts your account, and any app you sign in to, can still read it.`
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
   stays alive in its tab, so it does not (documented in §10.11).
10. **Folders in a space**: never offered; a group descriptor folder is never
    drawn as a folder.

### 12.4 Open questions for the coordinator

- Should the iPad Trackers screen keep the List | Board switch in the header
  (DD3) or move it to the toolbar as a native segmented `Picker` (Concept D
  look is the custom `Segmented`; recommendation: keep `Segmented` in the
  header).
- Should a phone tile long-press open the inspector content as a sheet
  (`.inspector` presents as a sheet in compact width)? The web opens the
  page; recommendation: keep opening the page, offer the preview in the
  context menu.
- Health-backed trackers (12.2) need a data-model decision before the
  create and settings screens can be finished for them.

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
`check-glyphs.mjs`.

| TrackerKit module | Port of | What it gives the views |
|---|---|---|
| `Trackers/BoardGroups.swift` | `utils/boardGroups.js`, `utils/trackers.js` | `checkinGroups`, `folderGroups`, `filterGroups`, `countTrackers`, `folderPickList`, `folderMembersToSave`, `moveMember`, `isSpaceDescriptor`, `trackerFolders`, `groupTracks`, `archivedTracks`, `matchesQuery`; the group titles and metas |
| `Trackers/OneTap.swift` | `utils/oneTap.js` (+ `TrackerListRow.sheetWord`) | `oneTapFor(tracker, entries, running)` → action, label, accessibility label, done, pressed, step; the sheet word (`Pick`, `Note`, `Rate`, `Log`) |
| `Trackers/BoardTiles.swift` | `utils/boardTiles.js` | `boardWeek`, `tileModel` (kind, value, unit, meta, metaShort, note, deskNote, caption, chart props, action, summary, compact), `rowReading`; the day letters and long names |
| `Trackers/TrackerPage.swift` | `utils/trackerPage.js` | `visibilityOf`, `inSpace`, `sourceName`, `goalRowWords`, `askedIn`, `foreignCopy`, `listWords`, `latestPerDay`, `goalScopeOf`, `scopeWords`, `heroModel`, `monthModel` (+ `monthMeta`; no meta with nothing logged), `shiftMonth`, `weekStats`, `rowWords`, `historyItems` (with `at`), `mainAction`, `missingState` → `MissingState`, `remoteReadFailure` → `RemoteReadFailure`, and `loadNotice` → `LoadNotice` (from `shared/LoadNotice.jsx`; 05 §2.5.8) |
| `Trackers/OwnRecords.swift` | `utils/ownRecords.js` (05's `Util/Trackers/OwnRecords.swift`) | `OwnRecords.state(store, online:)` → `OwnRecordsState` (`known`, `wait`, `offline`, `failed`): whether Track this too may trust that you have no copy (§9.3) |
| `Trackers/TrackerPageLog.swift` | `utils/trackerPageLog.js` (shared with the log sheet, file 11) | `refusalFor`, `loggableTrackers`, `logDateFor`, `presetWrite`, `logLabel`, `privacyFor`, `longDay` |
| `Trackers/EntryActions.swift` | `utils/entryActions.js` | `editTargetFor`, `deleteActionFor`, `photoCount`, `deletedWords`, `deleteEntry` (store calls injected as a `@MainActor protocol EntryDeleteActions` (05's name; `TrackerStore` is `@MainActor`, so a nonisolated protocol would not let it conform under Swift 6 strict concurrency); the photo confirm as a `@MainActor (Int) async -> Bool` closure, and an entry with photos and no confirm is refused (`false`, nothing written); the toast as `(String, ToastKind, ttl, ToastAction?) -> Void`; it toasts `Entry deleted` (info, 6 s, `Undo` → `restoreEntry`) or, with photos and no Undo, `Entry and its photo deleted` / `Entry and its {n} photos deleted` (info, default ttl); a number entry is cleared by date (`clearDay(t, date)`), every other by rkey), `liveEntryFor`, `readingOf` |
| `Time/TimeTracking.swift`, `Time/Clock.swift` | `utils/timeTracking.js`, `utils/clock.js`, the clock toasts of `useTrackerClock`/`useArmedClock` | `weekEntries`, `weekByCategory`, `todaySessions`, `clockModel`, `stopWords`, `categoryChoices`, `startCategory`, `segmentsFit`, `liveConflicts`, `conflictChoice`, `categoryIssues`, `renameCategory`, `removeCategory`, `restoreCategory`, `moveCategory`, `canAddCategory`, `NO_CATEGORY`; `elapsedSeconds`, `timeTrackers`, `armedClockTracker`, `LastClockStore` (per DID), `lastCategoryFor`, `ClockWords.stopped/startedOver` |
| `Lists/Journal.swift` | `utils/journal.js` | `JOURNAL_LIMITS`, `JOURNAL_PAGE`, `newestEntries`, `dayHeading(date, now, locale)`, `photosOf`, `entryName`, `journalItem`, `journalDays`, `photoLabel`, `photoName`, `stepPhoto`, `keptPhotos`, `photoRoom`, `imagesForEdit`, `composerBlocker`, `choiceOptions`, `SPACE_PHOTOS`, `deleteEntryWords`, `savedWords` |
| `Projects/ProjectSteps.swift`, `Projects/Project.swift`, `Pace.swift` | `utils/projectSteps.js`, `utils/project.js`, `utils/pace.js` | `resolveMilestones`, `stepsInOrder`, `linkedNote`, `projectProgress`, `clampStepTitle` (graphemes and UTF-8 bytes), `canLinkFrom`, `linkCandidates`, `linkedLine`, `stepNote`, `stepsModel`, `stepsMeta`, `finishByWords`, `paceLine`, the draft edits (`addStep`, `renameStep`, `removeStep`, `restoreStep`, `moveStep`, `linkStep`, `linkedTitle`, `untitled`), `projectPace` |
| `Games/Game.swift`, `Games/GameScorecard.swift`, `Games/Cricket.swift`, `Games/CricketTurn.swift` | `utils/game.js`, `utils/gameScorecard.js`, `utils/cricket.js`, `hooks/useCricketTurn.js` | `liveMatchRkey`, `RESULT_WORD`, `resultModeOf`, `scoreWord`, `recordLine`, `matchReading`, `matchWho`, `derivedResult`, `endButton`, `matchRecord`; `RESULTS`, `resultModes`, `isVersus`, `isCricket`, `roundFieldsOf`, `blankRound`, `parseNumber`, `roundFromDraft`, `roundErrors`, `roundToDraft`, `sideWords`, `roundRows`, `matchTotals`, `totalUnit`, `cricketTurnWords`, `marksWords`, `cricketGrid`, `pendingWords`, `recordRows`, `headToHeadRows`, `recentOpponents`, `matchHead`, `oppName`, `gameLocks`, `scoreFieldOptions`, `draftResultMode`, `restoreRoundOps`; `cricketState`, `deriveCricketResult`, `cricketDecided`, `markGlyph`; the turn as a value type (`bump`, `clear`, `commit` → field values and the thrower swap) |
| `Datasets/Dataset.swift`, `Datasets/Rollup.swift` | `utils/dataset.js`, `analytics.parseRollupExpr/evalRollup` | `FIELD_TYPES`, `NUMERIC_FIELD_TYPES`, `MEASURE_FIELD_TYPES`, `lastSession`, `bestByName`, `bestPerField`, `namingField`, `fieldDisplay`, `fieldFigure`, `fieldHead`, `serializeFields`, `fieldsToRows`, `rollupsToRows`, `serializeRollups`, `numericFieldKeys`, `slug`, `isValidExpr`, the whitelisted shunting-yard parser (no `NSExpression`) |
| `Boards/Dashboard.swift`, `Boards/Charts.swift`; the share functions in 06's `Util/Social/Share/ShareBoard.swift` (06 §6 item 2: one file, owner 06; not a `Boards/` file) | `utils/dashboard.js`, `utils/charts.js`, `utils/shareBoard.js` | `liveBoards`, `boardName`, `boardOptions`, `boardForKey`, `boardNameError`, `boardCharts`, `deleteBoardWords`, `moveChart`, `phoneSpans`, `placeChart`, `chartPickList`, `archivedChartable`, `chartRefusal`, `chartKinds`, `RANGES`, `PERIODS`, `AGGREGATIONS`, `STATS`, `ratePeriod`, `statOptions`, `goalRate`, `rateFigure`, `hasGoalLine`, `defaultDraft`, `draftFromWidget`, `draftFields`, `sourceOptions`, `leadStat`, `lineGoalTop`, `barGoalTop`, `heatmapColumns`, `widgetTile`; `CHARTABLE`, `datasetSources`, `chartableTrackers`, the widget model; `ShareBoard.boardSharePayload`, `chartSharePayload`, `chartShareable`, `chartLine` (06's statics, each taking the `now`, `cal` and `locale` the tiles drew with, so a post says what the board showed; `Dashboard.widgetTile`, `boardCharts` and `boardName` are statics too, 05 §3.3) |
| `Forms/TrackerForm.swift` | `utils/trackerForm.js` | `KINDS`, `AUTO_KIND`, `kindById`, `kindOf`, `pickKind`, `NOTE_STYLES`, `setNoteStyle`, `NUMBER_INPUTS`, `inputWords`, `precisionOptions`, `setPrecision`, `rescaleGoal`, `createBlocker`, `settingsBlocker`, `removedParts`, `setColumns`, `setTotals`, `setPolarity`, `copyName`, `folderChoices`, `STEPS`, `ONE_PAGE`, `stepForPath`, `pathForStep`, `stepBlocker`, `reachableStep`, `stepValue`, `searchIdeas`, `draftFromIdea`, `ideaWords`, `shapeOf`, `questionFor`, `previewModel`, `autoPreviewTile`, `projectStepsWords`, `goalLineFor`, `defaultGoal`, `VISIBILITY`, `checkinsWith`, `membershipToggles`, `checkinTitle`, `draftFromTracker`, `keepRowIds` (05 §2.3.22), `locksFor`, `sameValue` (stable compare), `settingsPatch`, `previewTracker`, `draftChanged`, `checkinWhen`, `mergeMilestones` |
| `Forms/TrackerDraft.swift` | `utils/trackerDraft.js` | `EMPTY_DRAFT`, `buildFields` (the one producer of record fields), `blockerFor`, `applyPreset`, `presetFor`, `draftFromPreset`, `withConnection`, `withDefaultGoal`, `clampText(_:graphemes:bytes:)`, `cleanRating`, `cleanCategories`, `addCategory`, `clampCategory`, `emptyPreset`, `serializePresets`/`deserializePresets`, `namePlaceholder`, the limits (`MAX_RATING_LABELS`, `CATEGORY_MAX_CHARS`, `MAX_CATEGORIES`, …) |
| `Forms/TrackerSettings.swift` | `utils/trackerSettings.js` | `lockNote`, `goalScaleOf`, `goalPeriods` (→ the "Met 3 of the last 4 weeks." note), `categoryRows`, `goalEquals`, `plural` |
| `Forms/GoalForm.swift` | `utils/goalForm.js`, `GoalFields.startGoal`, `nudges` | `GOAL_KIND_WORDS`, `goalKindsFor`, `reachAggFor`, `defaultAgg`, `resolveBinding`, `bindingOptions`, `bindingId`, `goalContext`, `goalFormFrom`, `goalFromForm`, `goalFormSignature`, `goalTargetSpan`, `goalFormPace`, `goalFormDuration`, `startGoal`, the stepper nudge labels with the singular unit |
| `Connections/ConnectionForm.swift`, `Connections/Connection.swift` | `utils/connectionForm.js`, `utils/connection.js` (`knownSource`, `usualDateField`, `looksLikeNsid`, `countsRecords`, `unitFor`, `FILTER_OPS`, `deriveEntries`, `cleanConnection` live in `connection.js`), plus two exports of the screen file `ConnectionFields.jsx` (`autoUnitHint`, `CONNECTION_HONESTY`) | `KNOWN_SOURCES`, `knownSource`, `usualDateField`, `countsRecords`, `unitFor`, `FILTER_OPS`, `looksLikeNsid`, `sourceOf`, `sourceChoices`, `typedError`, `hiddenWhy`, `namePlaceholderFor`, `metricOptions`, `metricTitle`, `needsField`, `fieldChoices`, `dateChoices`, the condition editors, `conditionError`, `connectionBlocker`, `readyConnection`, `refineMeta`, `followUnit`, `withSource`, `withMetric`, `chooseSource`, `chooseMetric`, `editableConnection`, `previewFacts`, `previewWords`, `last7Label`, `connectOffer`, `sourceLocked`, `changesSource`, `definitionChanged`, `metricChanged`, `keptDays`, `shapeScale`, `recountWords`, `checkinStopWords`, `summaryRows`, `autoUnitHint`, `CONNECTION_HONESTY`, `deriveEntries`, `cleanConnection` |
| `Sharing/ShareTriggers.swift`, `Sharing/ShareCompose.swift` | `utils/shareTriggers.js`, `utils/shareCompose.js` | `TRIGGERS`, `triggersFor`, `triggerFor`, `clampEvery`, `shareUnitWords`, `everyText`, `autoShareWords` |
| `Social/Engagement.swift` | `utils/engagement.js` | `ENGAGEMENT_OPTIONS`, `engagementOptions(default)`, `effectiveEngagement`, `engagementToSave`, `engagementLabel` |
| `Spaces/SpacesView.swift`, `Moderation/Moderation.swift` | `utils/spacesView.js`, `utils/moderation.js` | `remoteSpaceWhy`, `personWords` |
| `Export/ExportData.swift` | `utils/exportData.js` | `trackerCsv(tracker, entries, ctx)` (a project writes its steps; every cell, the header row too, through 05's `csvCell`, which quotes on `"`, `,`, `\r` or `\n` and puts a `'` before text a spreadsheet would run as a formula) as `Data` + `{slug(name)}.csv` (`text/csv;charset=utf-8`), the file's text led by a UTF-8 byte order mark (`\uFEFF`, `exportData.js:137`) so a spreadsheet reads it as UTF-8; the JSON file has **no** pure builder on the web (it is built inline in `exportTrackerJson`): `{ exportedAt: ISO now, tracker: { uri, value }, entries: [{ rkey, value }] }`, pretty-printed (2-space), `{slug(name)}.json`, `application/json`; port it as `trackerJson(tracker, entries, now:)` (05 already names it) taking `now` instead of `new Date()` |
| `Emoji/EmojiSearch.swift` | `utils/emojiSearch.js` | `suggestEmojis(name, limit)` |
| shared, already in other files | `utils/goals.js`, `metrics.js`, `analytics.js`, `readings.js` (`fmtReal`, `fmtShort`, `figureFor`, `weekNumberFigures`), `kept.js` (`paceFor`), `dates.js`, `duration.js` (`formatDurationPadded`, `formatElapsed`), `format.js`, `scale.js`, `labels.js`, `trackerGlyph.js`, `constants/kinds.js`, `constants/gamePresets.js`, `constants/onboardingPresets.js`, `constants/spaces.js` | the engines the models above call |

State machines that are pure enough for TrackerKit (value types with
reducers; the app-target view models only bind them to the store):

- `TrackersViewState` (view, group, query, boardKey, weekOffset, selection;
  selection dropped when the selected tracker leaves the shown groups).
- `FolderSheetDraft` (name, chosen order, moves with the announcement words,
  `blocker`, the members to save).
- `ChartDraft` (the chart sheet: draft, refusal, `changed` vs the saved
  widget, the fields to save).
- `TrackerSettingsDraft` (port of `useTrackerSettings` minus the writes:
  initial, draft, goal baseline with the normalise-once rule, share, check-in
  and folder picks, new folder name, `changes`, `dirty`, `blocker`,
  `removed`, `adoptConnection`, `clearConnection`; `save` becomes a list of
  store operations the view model performs in order).
- `CreateTrackerState` (port of `useCreateTracker` + `useTrackerDraft` minus
  the writes: draft, step, `reachableStep`, visibility choice with the
  account default, space choice, check-in and folder picks,
  `checkinsBlocked`, `seedGoal` once, the create plan).
- `GoalFormState` (port of `useGoalForm`: re-init on signature, first emit
  is a normalisation, every edit emits a complete goal).
- `ConnectionEditorState` (port of `useConnectionEditor` minus the writes:
  begin, cancel, draft, offer, locked, shapes, unit/scale, kept days,
  `scaleFixed`, `saveScale`, `changed`, `dirty`, `blocker`, import choice,
  the save toast words).
- `ConnectionFormState` (port of `useConnectionForm`'s state: repo status,
  sample per collection, preview keyed by the ready connection with a
  450 ms debounce and stale-answer dropping; the reads injected).
- `ProjectStepsEditor` (the draft step edits with Undo positions) and
  `CategoryListEditor` (rows with stable ids, issues, Undo).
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
| Folder name (`trackers/FolderTools.jsx`, module-private `MAX_NAME`) | 64 (trimmed, then cut to 64); a folder made from a tracker's settings or New tracker is clamped to 100 graphemes / 200 bytes instead |
| `SECTION_IDS`, `SECTION_TITLES` (`settings/Sections.jsx`) | `details input goal checkins sharing connection more` → `Details`, `How you log it` (`Steps` for a project), `Goal`, `Check-ins`, `Sharing`, `From another app`, `More`; the Goal section's meta is `Optional` |
| `SPACE_ONLY_YOU` (`settings/WhoFields.jsx`) | `Only you. It can’t be moved out later.` (the space card's words when your own space is the only one) |
| `engagementSpaceReason(place)` (`settings/WhoFields.jsx`) | `` `A tracker in ${place \|\| SPACE_OR_GROUP} can’t be liked or replied to.` `` (`place`: `Groups.spacePlace` words); with no place, `A tracker in a private space or a private group can’t be liked or replied to.` New tracker's who step and the one-page form pass the place picked (`Steps.jsx:163`, `OnePage.jsx:50`) |
| `NEW_AUTO_TRACKER_PATH` (`settings/ConnectionSection.jsx`) | `/trackers/new?kind=auto` → `FlowRoute.newTracker(step: .kind, kind: .auto)` |
| `isMine(uri, did)` (`tracker/Tracker.jsx`) | `splitAtUri(uri)?.did == did` (both non-nil): your repo, so a missing tracker is "gone", not someone else's |
| `GONE_TITLE`, `GONE_LINE`, `UNRESOLVED` (`tracker/Tracker.jsx`, module-private) | the §7.1 state words by `why`: titles `This tracker didn’t load`, `This tracker isn’t on this device yet`, `This tracker is gone`, `This tracker wasn’t saved`; lines (offline, gone, refused) and the unresolved handle's three cards, quoted in §7.1 |
| `FAILED_LINE` (`shared/MissingRecord.jsx`) | `The server didn’t answer. Check the connection and try again.` (a `.failed` card's message when it passes none) |
| `madeState(toastId)` / `useRefusedCard(uri, active)` (`shared/MissingRecord.jsx`) | the made toast's id riding to the new page (valid for this page load), and the refused card's claim plus that toast's dismissal; natively `MadeToasts` (app side, this launch) and `.claimRefused(uri, active:)` (§7.10) |
| `loadNotice({ status, loadedAt, settledAt, total, online, stale })` (`shared/LoadNotice.jsx`) | pure, in TrackerKit beside `missingState`: 05 §2.5.8 defines it as `TrackerPage.loadNotice(status:loadedAt:settledAt:total:online:stale:) -> LoadNotice?` with its vectors; the rule and words in §7.10; `stale` defaults to `These may be out of date: [App name] couldn’t read them all.` (`STALE_LINE`, `TrackerPage.staleDefault`) |
| `focusRowAt(rows, index)` (`tracker/focusRow.js`) | after `Show older …` (History, Journal), focus the first new row's first button, else the row, on the next frame |
| `TRACK_TOO_WAITS` (`friends/trackToo.js`, shared with 13 §2.12) | by `OwnRecordsState`: `wait` `Your trackers are still loading.`; `failed` `Couldn’t load your trackers, so whether you track this already isn’t known.`; `offline` `Your trackers load when you’re back online, and then you can track this too.` (each also has a lower-case phrase for a button's name: `your trackers are still loading`, `your trackers couldn’t be loaded`, `your trackers load when you’re back online`) |
| `useTrackerName(uri)` (`tracker/useTrackerName.js`) | the store tracker's name, else `Tracker` (the settings page's back label) |
| `focusTimeFoot()` / `focusGameFoot(delay)` (`time/TimeParts.jsx`, `game/GameFoot.jsx`) | after Discard / an end: focus the foot's primary (`Start` / `Start a match`), else the screen; `focusGameFoot` waits 320 ms after a sheet (`AFTER_SHEET_MS`) |
| `editEntry(tracker, entry)` (`tracker/History.jsx`) | see §7.5 |
| `useBoardControls({ phone, board })` (`boards/BoardControls.jsx`) | the board picker, `New board`, the board's `⋯` and their sheets (§5.2): `BoardControlsModel` in the app target |
| `holdUndo(id)` / `dropUndo()` (`boards/undoToast.js`) | one held chart Undo toast at a time; holding a new one dismisses the old; any sheet over the board drops it (`BoardUndo`) |
| `ARMED_MS` (`trackers/ViewSwitch.jsx`) | 5000 ms focus hand-off across the web's List/Board remount; **not ported** (one native screen, §1.3) |
| `PREVIEW_DELAY` (`hooks/useConnectionForm.js`), `SHORT_LIST` (`settings/ConnectionFields.jsx`) | 450 ms preview debounce; 6 source choices before `Show all {n}` and the search field |
| `segmentsFit` first paint (`hooks/useTimeCategoryFit.js`) | before the row is measured (or with no measurer) the answer is `labels.count <= 3`; measured with the display font at 700, 16 pt phone / 15 pt iPad |
| `connectionNoteWords(note, connection)`, `notedHero(hero, noted)`, `notedTile(model, noted)` (`settings/connectionNote.js`) | a connection that isn't counting: `{ row: "New ones aren’t being counted", settings: … }` for `uncounted`/`undated` (§10.9's words), else nil; the head with no figure and the note `{row}.` (§7.6); the tile with no figure, chart or action and `summary`/`note` the row's words (§4.4) |
| `previewReadings(t, entries, now:, ctx:, group:, noted:)`, `previewNoted(note, stored, draft)` (`settings/previewReadings.js`) | the settings preview's tile and row line, read as the board and the list read them (§11.6) |
| `useOwnSpaceState(uri, active)` and `OwnSpaceRecord` (`tracker/OwnSpaceRecord.jsx`) | `OwnSpaceStateViewModel` and `OwnSpaceRecordView` (§7.1), over `SpacesView.ownSpaceRecordState`; `SETTLE_MS` 15 000 |
| `LockedFoot` (`tracker/TrackerFoot.jsx`) | §7.4's locked foot over `closedLockOf` and `CLOSED_STOP_WORDS` |
| `cardStart` (`hooks/useTrackerSettingsPreview.js`, module-private) | the settings preview card's opening figure: a count, today's value at the tracker's precision (`0` when none); an amount, `CheckinFlow.amountStart(t, entries, today)` at its precision; nil for every other kind |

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
  `SPACE_ONLY_YOU`, `engagementSpaceReason`, `NEW_AUTO_TRACKER_PATH`,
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

### 2026-10-31: refresh against the web at `origin/main` (efc5032)

The sections above were written from `80b1978` (2026-10-19). This pass read
`git diff 80b1978 origin/main` for every file in this slice's scope (35
files under `src/screens/{trackers,tracker,boards,create,shared}`,
`useRemoteRecord`, `useDashboardBoard`, `useTrackerSettings`, and the utils
they call), then the changed components whole on `origin/main` with `git
show`, and edited the sections in place. Strings are quoted from that
source. No lexicon, SQL or record format changed in the range.

What changed in this file:

- **A failed load is never read as none** (P6.18, web architecture rule 9):
  §2.7 the list's states (`Your trackers didn’t load` only with nothing
  made since, `Check the connection and try again.` / `They load when
  you’re back online.`, every tracker archived, the phone's `No trackers
  yet` with only `Show me ideas`), the `LoadNoticeView` lines over the list,
  board, page, history and settings, and `.loadErrorCard(active:)`; §4.5 the
  board's archived state (`Your tracker is archived` / `Every tracker is
  archived`, `See it in the list` / `See them in the list`, tools reduced to
  the picker); §5.1 a linked board waits for a whole load (`missingState`)
  and BoardPending (`Loading the board`, `This board isn’t on this device
  yet`, `This board didn’t load`, `Show your trackers`); §7.1 the route's
  states rewritten over `missingState`, the unresolved handle and the
  refused tracker (`This tracker wasn’t saved`, `.claimRefused`), with
  `TrackerSkeleton`; §9.1 and §9.2 someone else's read (`missing` vs
  `failed`/`offline`, `retry`, `busy`, the blocked-by hold failing closed,
  the new titles and lines); §10.2 the settings' states (unresolved handle,
  refused, offline, failed). New §7.10 specifies the shared views
  (`TryAgainButton`, `MissingRecordView`, `LoadNoticeView`) and the made
  toast's hand-off (`MadeToasts`, the web's `madeState`), used by §10.10,
  §11.7 and §9.3.
- **Signed-out public pages** (P6.19, D-22, following 00 §8 I-3): §1.2
  which tracker routes are public; new §9.4 (every tracker is the read-only
  page, the eyebrow `{person}’s tracker`, no More or Track this too, the
  public way back, `What is [App name]?` for an unresolved handle); §7.1's
  first row; §7.8.
- **Copy and names:** the row toggle's one name `{name} done today` (§2.5);
  the board tile's link `{name}. Show in the panel` or the title alone
  (§4.4, §4.7); a chart tile's `{heading}. Open {name}` (§5.4); the heatmap
  alt without `the most 1 in a day` (§5.4); `A board holds 100 charts. Remove
  one to add another.` (§5.3); the chart sheet's archived lines, `That didn’t
  save. Try again.` and no `Add the chart` with nothing to chart (§5.6); the
  foot's `Add past session for {name}`, `Same again: {Thursday}’s session`,
  `Mark done: {name} today` / `Done: {name} today. Undo`, the yes or no pick
  no longer a toggle, no project foot without steps (§7.4, §7.9, §8.1); the
  owner's decision on `Log {name}` (§7.4, §12.3); history's `Change the
  entry from {day}, {at}` and the empty full history (§7.5); no month meta
  with nothing logged (§7.3.1); `No steps yet.` only when read only (§8.3);
  `Log a past one: a match of {name}` (§8.4); `Tracking it`, the
  `TRACK_TOO_WAITS` hold and `{name} is in your trackers now.` (§9.3);
  `Logged as` (§10.5); the move announcements for categories and steps
  (§10.5.1, §10.5.4); the connection form's error lines (§10.9); the
  settings and history titles VoiceOver hears with the name (§7.1, §10.1).
- **Behaviour:** settings follow a stored change while clean through
  `keepRowIds` and restart the goal form on a new goal (§10.11); New
  tracker's focus on a blocked press with no kind, the always-mounted reason
  line and focus to each new step's title (§11.2), the one page's blocker
  order (§11.5), the no-steps preview tile (§11.6); focus after `Show older`
  (§7.5, §8.2); `deleteEntry` refuses an entry with photos without a confirm
  (§13); the share payloads take `now` (§13).
- §12.3 item 2 (which strings are still straight) and item 3 (D-8 decided,
  the new `notEncrypted` sentence); §13 and §13.1 rows for `missingState`,
  `remoteReadFailure`, `OwnRecords.state`, `archivedChartable`, `keepRowIds`,
  `loadNotice`, `FAILED_LINE`, `madeState`, `focusRowAt`, `TRACK_TOO_WAITS`.

Cross-file pass (same day), from the other specs' editors, each checked
against `origin/main` (`MoreSection.jsx`, `trackToo.js`, `FolderTools.jsx`,
`shareBoard.js`, `nav.js#publicPageOf`) and the other file:

- The conventions say `createTracker`, `copyTracker`, `createFolder` and
  `createDashboard` return `RepoRecord?` and how a caller unwraps it (02
  §3.4).
- §5.2 board share and §5.6 chart share call 06's static
  `ShareBoard.boardSharePayload` / `chartSharePayload` with the `now`,
  calendar and locale the tiles were drawn with; §13's row puts the share
  functions in 06's `Util/Social/Share/ShareBoard.swift`.
- §9.4 Back names `PublicBack`'s parent (`profilePath(owner)`, `Profile`)
  and the cold stack `[owner's profile, tracker]`; which addresses are
  public (the permalink and `/history`; `/log` and `/edit` show the
  sign-in); failed reads may use 11's `LoadRetry` with the page's own read.
- §13 and §13.1: `loadNotice` is now defined in 05 §2.5.8
  (`TrackerPage.loadNotice`, `LoadNotice`).
- Already here, unchanged: the refused card and `.claimRefused` on the page
  and settings, `.loadErrorCard(active:)` on the list, board, page and
  settings, §9.4 itself, I-32's `Log Run` and D-8 in §12.3, and every 05
  model change the foot, history, month, chart sheet and preview read
  (the aria names, no project foot, `at`, `monthMeta`, `archivedChartable`,
  `No steps yet`, `deleteEntry`'s confirm, `keepRowIds`, `missingState`,
  `remoteReadFailure`).

Left for the spaces pass (the web's spaces layer is being rewritten): §9.1
`useSpaceRecord` (the web added a `signedout` reason), §9.2's space branch
(the web curls `This tracker can’t be shown` and maps the reasons to
`.offline` / `.failed` with Try again), §11.5's `Which space` (the web now
labels it `In which space`), and every other space section of this file.

Not run: no harness shots or check scripts were run for this pass; the
string and state claims were read from the source, not exercised.

Verification pass (same day): every hunk of `git diff 42b6ecb~1` for this
file was checked against `origin/main` with `git show` (`Trackers.jsx`,
`Board.jsx`, `BoardTile.jsx`, `useDashboardBoard.js`, `DashboardView.jsx`,
`ChartSheet.jsx`, `WidgetTile.jsx`, `dashboard.js`, `Tracker.jsx`,
`TrackerSkeleton.jsx`, `TrackerFoot.jsx`, `History.jsx`, `focusRow.js`,
`Journal.jsx`, `ProjectSteps.jsx`, `RemoteTracker.jsx`, `useRemoteRecord.js`,
`useChallengeBlocks.js`, `TrackerSettings.jsx`, `useTrackerSettings.js`,
`InputFields.jsx`, `CategoryEditor.jsx`, `StepsEditor.jsx`,
`ConnectionFields.jsx`, `NewTracker.jsx`, `Preview.jsx`, `trackerForm.js`,
`trackerPage.js`, `oneTap.js`, `entryActions.js`, `ownRecords.js`,
`trackToo.js`, `nav.js`, `shared/MissingRecord.jsx`, `shared/LoadNotice.jsx`
and its CSS). All 53 quoted state strings checked were found verbatim in `src/`;
the cited 02, 05, 06, 11 and 13 names (`RepoRecord?` returns,
`.loadErrorCard`, `.claimRefused`, `TrackerPage.loadNotice` and
`staleDefault`, `OwnRecords.state(_:online:)`, the `ShareBoard` statics,
`PublicShell`, `PublicBack`, `LoadRetry`, `MadeToasts`) exist as cited. No
spaces-layer text changed: §9.2's space branch keeps its old words and
`Which space` stays for the spaces pass. No [A] item of 12-1 to 12-9 was
missed. Corrected here:

- §5.4 the heatmap alt: the last clause shows when the busiest day's figure
  is not exactly 1 (the JS tests `top !== 1`), not "more than 1", which
  would drop it for an amount like 0.5.
- §7.10 `TryAgainButton`'s default size `.md` -> `.lg`: the web passes no
  size, and `Button`'s default is `lg` (the list's failed card).
- §9.1 the blocked-by read is named as 13 §1.3's `BlockedBy` (the port of
  `useBlockedBy`), as 13 names it.
- §9.3 a press on Track this too while `.wait` does nothing (the busy
  `Button` ignores presses); only `.failed` and `.offline` toast, so
  `Your trackers are still loading.` comes only from 13's
  `TrackThisToo.copy`.

### 2026-11-01: spaces and groups (pass 2, D-24, D-25)

Re-specified against this branch's web code (read while waves 6b and 6c
were landing): `screens/tracker/{Tracker,TrackerBody,TrackerFoot,History,
RemoteTracker,OwnSpaceRecord,TrackerSettings}.jsx`, `tracker/time/TimeParts.jsx`,
`tracker/game/GameParts.jsx`, `tracker/settings/{SharingSection,WhoFields,
MoreSection,ConnectionSection,connectionNote,previewReadings}.js(x)`,
`trackers/{TrackerListRow,BoardTile}.jsx`, `shared/{MissingRecord,LoadNotice}.jsx`,
`hooks/{useSpaceRecord,useTrackerSettings,useCreateTracker}.js`,
`utils/{spacesView,boardTiles,dashboard,trackerPageLog,journal}.js`, and the
store's leak words (`trackerStore.js#LEAK_REFUSED`).

Replaced: §9.1 to §9.4's space branch (`useSpaceRecord`'s order of reasons,
the confirm, `remoteSpaceWhy` for a group, `trackerVisibility`, the leads);
§2.5's reading words (`spaceRowWord`, the connection note) and held rows;
§4.4's closed and noted tile; §7.1's `OwnSpaceRecordView`; §7.3's `locked`;
§7.4's locked foot (Stop still works); §7.6's noted head; §8's read-only
steps, history, journal, today's sessions, Discard and the match; §10.2's
lock and `OwnSpaceRecordView`; §10.8's `SpaceVisibility`; §10.9's
uncounted and undated words; §10.10's lock and `copyLockOf`; §10.11's
refused save and `Saved, but some changes didn’t go through.`; §11.5's In
which space over `writableGroups`; §11.6's `previewReadings`; the chart,
widget, photo and match privacy words; the stale line `These may be out of
date: [App name] couldn’t read them all.`

Facts not exercised: no Swift compiled, no harness or check run. The
`partial` line (`… not all of it could be read. …`, wave 6c G4) and More's
Duplicate in an open group (G1) landed while this was written; the report
says so.

### 2026-11-01: final sweep (working tree over `a1a2ca3`)

Against the final code sweep's working tree over `a1a2ca3` (S1 to S8, uncommitted when read on 2026-11-01; its line numbers are cited as that tree has them). Changed: the lock note's one-entry verb (`uses`, S4);
More's Duplicate through `duplicateLockOf` with `writable`, `gate` and
`covered`, and its six lines in one frame with the store's toast (S3, S7);
`createTracker`'s refusal names the new reasons; `engagementSpaceReason`
is the one form, its `ENGAGEMENT_SPACE_REASON` constant gone from the web
(S8); `remoteSpaceWhy` and `ownSpaceRecordState` word an Open Social group
`a group` (S2); the wave 6e notes name `a1a2ca3`. `check-trackers` (394) and
`check-tracker-models` (927) pass on that tree. No Swift was compiled.
