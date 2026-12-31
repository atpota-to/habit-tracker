// What a tracker's page reads and does (docs/ios/port/12-screens-trackers.md
// §7; `Tracker.jsx`, `TrackerBody.jsx`, `TrackerFoot.jsx`, `History.jsx`): the
// page, its history, the board's inspector and the foot under each share it.
// It keeps nothing of its own. Every figure and word is TrackerKit's, worked
// out from the store's records at the moment it is asked for, so a view that
// asks as it draws follows the store.
//
//     @TrackerPageModel private var page
//     MinuteClock { now in HeadView(page.hero(tracker, now: now, clock: …)) }

import SwiftUI
import TrackerKit

/// What a tracker's address shows (§7.1).
enum TrackerRouteState: Hashable {
    /// Its shape, while a handle in the link or the first load is out.
    case loading
    /// The link's handle didn't lead to an account.
    case unresolved(MissingRecord)
    /// Someone else's.
    case remote(String)
    /// One of yours that isn't here.
    case missing(MissingRecord)
    case history(TrackerRef)
    case page(TrackerRef)
}

/// One of the rows about a tracker (§7.3.2): "Asked in · Evening check-in".
struct TrackerAboutRow: Hashable, Identifiable {
    enum Kind: Hashable, CaseIterable { case askedIn, goal, finishBy, source, figures, visibility }

    /// Where it is changed.
    enum Target: Hashable {
        case checkins
        case checkin(String)
        case settings(TrackerSettingsSection)
    }

    var id: Kind
    var title: String
    var value: String
    var target: Target
    /// Who can see it, for its icon.
    var visibility: VisibilityKind?
}

/// What stands first under a workout's head: its newest route, or its place.
enum RouteHead: Hashable {
    case loading
    case route(RouteDrawing)
}

/// A page of what was logged, newest first.
struct TrackerHistory: Hashable {
    var items: [HistoryItem]
    /// All there is, shown or not.
    var total: Int
    /// Why a form's private values aren't in these rows.
    var note: String?

    var hasMore: Bool { total > items.count }
}

@MainActor struct TrackerPageViewModel {
    let store: TrackerStore
    let sync: SyncStatus
    let toasts: ToastCenter
    let clocks: ClockActions
    let router: AppRouter
    let clock: any StoreClock
    /// This device's Apple Health links; nil without them.
    var health: HealthDeviceStore?

    private var cal: JSCalendar { clock.cal }
    private var locale: Locale { clock.locale }
    private var viewer: UnitsViewer { store.unitsViewer }

    /// How many of History's rows a page shows, how many the inspector does,
    /// and how many more the whole history shows at a time.
    static let pageRows = 10, inspectorRows = 3, olderRows = 50

    // MARK: - The records

    /// The rows every figure here is worked out from, Apple Health's among
    /// them.
    func entries(of t: TrackerRef) -> [EntryRef] { store.readEntries(for: t.uri) }

    /// What a project's linked steps are judged by.
    func context(now: Date) -> ProjectContext {
        ProjectContext(trackers: store.trackers, entriesByTracker: store.effectiveEntriesByTracker, now: now, partsState: store.partsState)
    }

    var dates: Dates { Dates(cal: cal, words: DateWords(locale: locale, cal: cal)) }

    /// A project's words.
    var projectSteps: ProjectSteps {
        ProjectSteps(project: ProjectModel(engine: GoalEngine(cal: cal, viewer: viewer), log: .silent), words: dates.words, dates: dates)
    }

    private func device(_ t: TrackerRef) -> HealthDeviceEntry? { health?.entry(t.uri) }

    func name(of t: TrackerRef, or fallback: String) -> String {
        t.tracker.name.isEmpty ? fallback : t.tracker.name
    }

    func isArchived(_ t: TrackerRef) -> Bool { jsTruthy(t.value["archivedAt"]) }

    // MARK: - The address

    /// What to draw for the address (§7.1).
    func state(of record: RecordUriState, suffix: TrackerSuffix?) -> TrackerRouteState {
        guard let uri = record.uri else {
            return switch record.status {
            case .resolving, .ready: .loading
            case .missing: .unresolved(.unresolved(.missing, .tracker))
            case .offline: .unresolved(.unresolved(.offline, .tracker))
            case .failed: .unresolved(.unresolved(.failed, .tracker))
            }
        }
        if let tracker = store.tracker(byUri: uri) { return suffix == .history ? .history(tracker) : .page(tracker) }
        guard MissingRecord.isMine(uri, did: store.did) else { return .remote(uri) }
        let why = TrackerPage.missingState(store.loadFacts, online: sync.online)
        return MissingRecord.yours(why, .tracker, refused: store.wasRefused(uri)).map(TrackerRouteState.missing) ?? .loading
    }

    /// The first load failed and this page says so, so the toast needn't.
    func saysLoadError(_ uri: String?) -> Bool {
        guard let uri, store.status == .error else { return false }
        return store.tracker(byUri: uri) == nil && MissingRecord.isMine(uri, did: store.did)
    }

    /// Over figures this device kept when a refresh failed. A first load that
    /// failed is the app's toast.
    func loadNotice(stale: String) -> LoadNotice? {
        guard store.status == .ready else { return nil }
        return LoadNotice.make(store.loadFacts, total: 1, online: sync.online, stale: stale)
    }

    // MARK: - The head

    func hero(_ t: TrackerRef, now: Date, clock reading: ClockReading) -> HeroModel {
        TrackerPage.heroModel(t, entries(of: t), now: now, cal: cal, locale: locale, context: context(now: now),
                              liveSeconds: reading.liveFor(t.uri), viewer: viewer)
    }

    /// Import's sport, for a workout that takes logs.
    func importSport(_ t: TrackerRef) -> Workout.Sport? { t.isReadOnly ? nil : Workout.sportOf(t) }

    // MARK: - The body

    /// The metrics' tiles, less what the head or the goal's pace prints. One
    /// that reads a private column waits for the parts, or says why it can't.
    func tiles(_ t: TrackerRef, now: Date, clock reading: ClockReading) -> [MetricTile] {
        guard !TrackerMetrics.metricsOf(t).isEmpty else { return [] }
        let rows = entries(of: t)
        let head = TrackerPage.figureSpec(t, rows, now: now, cal: cal, locale: locale, where: .head, running: nil,
                                          context: context(now: now), viewer: viewer) ?? []
        let plan = TrackerPage.planFigureSpec(t, cal: cal).map { [$0] } ?? []
        let hold = store.privatePartsHold(for: t, entries: rows)
        let readsPrivate: (MetricDef) -> Bool = { FieldPrivacy.metricReadsPrivate(t, $0) }
        // A clock running here counts toward the time tracked, in its category.
        let live = reading.running.flatMap {
            $0.trackerUri == t.uri ? LiveSession(seconds: Double(reading.liveSeconds), category: $0.category) : nil
        }
        return TrackerPage.metricTiles(t, rows, now: now, cal: cal, locale: locale, live: live, skip: head + plan,
                                       wait: hold == .loading ? readsPrivate : nil,
                                       unavailable: hold == .unavailable ? readsPrivate : nil, viewer: viewer)
    }

    /// A goal's Pace and Checkpoints; nil with neither, or while the goal reads
    /// a private column whose values aren't here.
    func plan(_ t: TrackerRef, now: Date) -> GoalPlanSections? {
        let rows = entries(of: t)
        guard t.substrate != .project, store.goalHeld(t, entries: rows) == nil else { return nil }
        return TrackerPage.goalPlanSections(t, rows, now: now, cal: cal, locale: locale, viewer: viewer)
    }

    /// The month `anchor` is in. This one leaves its total to a tile that
    /// prints it.
    func month(_ t: TrackerRef, anchor: Date, now: Date, totalIsShown: Bool) -> MonthModel {
        TrackerPage.monthModel(t, entries(of: t), anchor: anchor, now: now, cal: cal, locale: locale,
                               withoutTotal: totalIsShown && isThisMonth(cal.dayKey(anchor), now: now),
                               context: context(now: now), viewer: viewer)
    }

    /// Whether a day's or a month's key is in the month of `now`.
    func isThisMonth(_ key: String, now: Date) -> Bool { cal.dayKey(now).prefix(7) == key.prefix(7) }

    /// The day's key, for `isThisMonth`.
    func key(_ day: Date) -> String { cal.dayKey(day) }

    /// "October", "October 2025".
    func monthTitle(_ month: MonthModel, now: Date) -> String {
        month.year == cal.parts(of: now).year ? month.name : "\(month.name) \(month.year)"
    }

    func shiftMonth(_ month: MonthModel, by delta: Int) -> Date? { TrackerPage.shiftMonth(month.key, by: delta, cal: cal) }

    /// Where it is asked, its goal, where it comes from and who can see it. A
    /// finish-by date never set is a row only where it can be set.
    func about(_ t: TrackerRef, now: Date, editable: Bool) -> [TrackerAboutRow] {
        var rows: [TrackerAboutRow] = []
        let asked = TrackerPage.askedIn(t, checkins: store.checkinList, device: device(t))
        // One that logs itself, or one in a space, is never asked for.
        if !asked.never {
            rows.append(TrackerAboutRow(id: .askedIn, title: "Asked in", value: asked.words,
                                        target: asked.href.map(TrackerAboutRow.Target.checkin) ?? .checkins))
        }
        if let goal = goalWords(t, now: now) {
            rows.append(TrackerAboutRow(id: .goal, title: "Goal", value: goal, target: .settings(.goal)))
        }
        if t.substrate == .project {
            let finish = projectSteps.finishByWords(t, now: now)
            if finish.set || editable {
                rows.append(TrackerAboutRow(id: .finishBy, title: "Finish by", value: finish.value, target: .settings(.input)))
            }
        }
        if Connections.hasConnection(t) {
            let library = Library.libraryApp(t)
            rows.append(library.isEmpty
                ? TrackerAboutRow(id: .source, title: "Counts",
                                  value: ConnectionForm.sourceOf(t.value["connection"]?.objectValue?["collection"]?.stringValue).name,
                                  target: .settings(.connection))
                : TrackerAboutRow(id: .source, title: "Kept in", value: library, target: .settings(.connection)))
        }
        // Where it fills in from, and where those figures are: yours alone.
        if editable {
            let standing = store.healthStanding(t)
            if let counts = standing.counts {
                rows.append(TrackerAboutRow(id: .source, title: HealthWords.countsRow, value: counts, target: .settings(.health)))
            }
            if let figures = standing.figures {
                rows.append(TrackerAboutRow(id: .figures, title: HealthWords.figuresRow, value: figures, target: .settings(.health)))
            }
        }
        let visibility = TrackerPage.visibilityOf(t)
        rows.append(TrackerAboutRow(id: .visibility, title: "Who can see it", value: visibility.word,
                                    target: .settings(.sharing), visibility: visibility.kind))
        return rows
    }

    /// Under the head of one Apple Health has nothing for yet.
    func nothingFromHealth(_ t: TrackerRef) -> String? { store.healthStanding(t).nothingYet }

    private func goalWords(_ t: TrackerRef, now: Date) -> String? {
        TrackerPage.goalRowWords(t, now: now, cal: cal, locale: locale, viewer: viewer)
    }

    /// A number's week in figures, less what a tile prints.
    func week(_ t: TrackerRef, now: Date, without shown: [WeekRowLabel]) -> [StatRow] {
        TrackerPage.weekStats(t, entries(of: t), now: now, cal: cal, locale: locale, viewer: viewer)
            .filter { row in !shown.contains { $0.rawValue == row.label } }
    }

    /// A form's last session, a line for each row, and its day: "Oct 17".
    func lastSession(_ t: TrackerRef) -> (day: String, rows: [(id: String, words: String)])? {
        let last = DatasetSchema.lastSession(entries(of: t))
        guard !last.rows.isEmpty else { return nil }
        let fields = t.tracker.fields ?? []
        return (dates.shortDate(last.date), last.rows.map {
            ($0.id, TrackerPage.rowWords(fields, $0, tracker: t, cal: cal, locale: locale, viewer: viewer))
        })
    }

    /// A form's best rows, less a column's a tile prints.
    func bests(_ t: TrackerRef, tiles: [MetricTile]) -> [String] {
        TrackerPage.formBests(t, entries(of: t), tiles, cal: cal, locale: locale, viewer: viewer)
    }

    /// A workout's Best, less what a tile prints.
    func workoutBests(_ t: TrackerRef, tiles: [MetricTile], now: Date) -> [WorkoutBestRow] {
        TrackerPage.workoutBestRows(t, entries(of: t), tiles: tiles, context: context(now: now), cal: cal, locale: locale, viewer: viewer)
    }

    /// The newest route of a workout that keeps them; nil without one, and
    /// where private ones can't be read.
    func route(_ t: TrackerRef, now: Date) -> RouteHead? {
        let rows = entries(of: t)
        if Self.waitsForRoute(store.routeHold(for: t, entries: rows), rows) { return .loading }
        return TrackerPage.latestRoute(t, rows, now: now, cal: cal, locale: locale, viewer: viewer).map { .route($0.route) }
    }

    /// Private routes not read yet are waited for only where there may be one:
    /// only an import carries a route.
    nonisolated static func waitsForRoute(_ hold: PartsHold?, _ rows: [EntryRef]) -> Bool {
        hold == .loading && rows.contains { jsTruthy($0.value["auto"]) }
    }

    // MARK: - History

    /// The page's History, or the inspector's Recent.
    func recent(_ t: TrackerRef, now: Date, compact: Bool) -> TrackerHistory {
        // A tile that reads a private column says already why its figure isn't there.
        let isSaid = TrackerMetrics.metricsOf(t).contains {
            FieldPrivacy.metricReadsPrivate(t, $0) && !TrackerMetrics.isBrokenMetric(t, $0)
        }
        return history(t, now: now, first: compact ? Self.inspectorRows : Self.pageRows, explains: !isSaid)
    }

    /// All of it, the first `first` rows of it.
    func history(_ t: TrackerRef, now: Date, first: Int, explains: Bool = true) -> TrackerHistory {
        let rows = entries(of: t)
        // Only the rows shown are written out: a tracker may hold thousands.
        let items = TrackerPage.historyItems(t, rows, now: now, limit: first, cal: cal, locale: locale, viewer: viewer)
        let note = explains && !items.isEmpty
            ? TrackerPage.privateHistoryNote(t, hold: store.privatePartsHold(for: t, entries: rows)) : nil
        return TrackerHistory(items: items, total: TrackerPage.historyCount(rows), note: note)
    }

    /// A long note in the inspector: "Slept badly, then a slow start…".
    static func cut(_ text: String) -> String {
        let units = Array(text.utf16)
        return units.count > 120 ? String(decoding: units.prefix(119), as: UTF16.self) + "…" : text
    }

    /// "12 entries", a workout's "11 runs".
    func countWords(_ t: TrackerRef, _ total: Int) -> String {
        if let sport = Workout.sportOf(t) { return Workout.countWords(Double(total), sport, locale: locale) }
        return "\(total) \(total == 1 ? "entry" : "entries")"
    }

    /// What History says with nothing logged. A journal's own rows read in the
    /// inspector as what they are.
    func nothingWords(_ t: TrackerRef) -> String {
        guard t.substrate == .list else { return "Nothing logged yet." }
        return TrackerPage.listWords(t).one == "pick" ? "Nothing picked yet." : "Nothing written yet."
    }

    /// Whether its rows can be opened to change: not one that logs itself, nor
    /// an archived one.
    func canEdit(_ t: TrackerRef) -> Bool { TrackerPageLog.refusal(for: t, device: device(t)).isEmpty }

    func canEdit(_ entry: EntryRef, of t: TrackerRef) -> Bool { canEdit(t) && isOurs(entry, of: t) }
    func canDelete(_ entry: EntryRef, of t: TrackerRef) -> Bool { canChange(t) && isOurs(entry, of: t) }

    /// Whether this one is changed here. What Apple Health filled in follows
    /// Apple Health, copied or not: the next reading would bring it back. Only a
    /// number's day that saves there too is typed over and cleared from here.
    private func isOurs(_ entry: EntryRef, of t: TrackerRef) -> Bool {
        isFilledIn(entry, of: t) ? isTypedThrough(entry, of: t) : isStored(entry, of: t)
    }

    /// A workout tracker's rows are its own beside the ones that come in.
    private func isFilledIn(_ entry: EntryRef, of t: TrackerRef) -> Bool {
        jsTruthy(entry.value["auto"]) && Connections.logsItself(t, device: device(t))
    }

    private func isTypedThrough(_ entry: EntryRef, of t: TrackerRef) -> Bool {
        t.substrate == .number && isFilledIn(entry, of: t) && canEdit(t)
    }

    /// A list's entries by day, the newest `limit` of them.
    func journal(_ entries: [EntryRef], now: Date, limit: Int) -> JournalPage {
        Journal(cal: cal, words: DateWords(locale: locale, cal: cal)).journalDays(entries, now: now, limit: limit)
    }

    /// Whether its rows can be changed at all. A connected number's follow
    /// their source.
    func canChange(_ t: TrackerRef) -> Bool { !(t.substrate == .number && Connections.hasConnection(t)) }

    /// Whether it is in the tracker, and not only shown here from Apple Health:
    /// there is nothing here to edit or delete of one that isn't.
    func isStored(_ entry: EntryRef, of t: TrackerRef) -> Bool {
        store.healthOverlay.entriesByTracker[t.uri] == nil || stored(entry, of: t) != nil
    }

    /// The row as the store holds it, never as a view of Apple Health drew it
    /// (C-231); nil once it is gone.
    private func stored(_ entry: EntryRef, of t: TrackerRef) -> EntryRef? {
        store.entries(for: t.uri).first { JSText.utf8Equal($0.rkey, entry.rkey) }
    }

    /// Opens the log sheet on one entry.
    func edit(_ entry: EntryRef, of t: TrackerRef) { router.editEntry(t, isTypedThrough(entry, of: t) ? entry : stored(entry, of: t)) }

    /// Deletes one, with Undo; one with photos only once `confirm` says so. The
    /// toast is said only of one that is really gone: the store refuses some.
    func delete(
        _ entry: EntryRef, of t: TrackerRef, confirm: @escaping @MainActor (_ photos: Int) async -> Bool
    ) async -> Bool {
        // A day of Apple Health's: what this app saved of it goes, and nothing
        // of it is an entry an Undo could put back.
        if isTypedThrough(entry, of: t) {
            store.clearDay(t, date: entry.value["date"]?.stringValue)
            return true
        }
        guard let entry = stored(entry, of: t) else { return false }
        return await EntryActions.deleteEntry(t, entry, actions: store, toast: { words, kind, ttl, action in
            guard stored(entry, of: t) == nil else { return }
            if let ttl { toasts.push(words, kind, ttl: ttl, action: action) } else { toasts.push(words, kind, action: action) }
        }, confirm: confirm)
    }

    // MARK: - The goal

    /// Start again: the same plan from today, written at once, with Undo.
    func startAgain(_ t: TrackerRef, now: Date) {
        guard let before = t.goal, let goal = GoalPace.startAgainGoal(t, now: now, cal: cal), goal != before else { return }
        var after = t
        after.value["goal"] = .object(goal.raw)
        store.setGoal(t, goal.raw)
        toasts.push("Started again: \(goalWords(after, now: now) ?? "").", .info, ttl: .milliseconds(6000),
                    action: ToastAction(label: "Undo") { [store] in
            // Over the tracker as it is then: another edit may have come between.
            store.setGoal(store.tracker(byUri: t.uri) ?? t, before.raw)
        })
    }

    // MARK: - The foot

    /// The main action and the quick pick beside it, or why there is neither.
    func foot(_ t: TrackerRef, now: Date) -> PageFoot {
        TrackerPage.mainAction(t, entries(of: t), running: store.runningTimer, device: device(t), now: now, cal: cal,
                               locale: locale, context: context(now: now), viewer: viewer)
    }

    /// Whether there is anything to put in a foot.
    func hasFoot(_ t: TrackerRef, now: Date) -> Bool {
        let foot = foot(t, now: now)
        return foot.main != nil || foot.quick != nil || !foot.reason.isEmpty
    }

    /// The quick pick.
    ///
    /// - Returns: Whether it logged with nothing felt yet: a yes or no and a
    ///   counter have the store's own haptic.
    @discardableResult func pick(_ quick: FootAction, of t: TrackerRef) -> Bool {
        let name = name(of: t, or: "Tracker")
        switch quick.kind {
        case .preset:
            guard let preset = quick.preset else { return false }
            // Under a weekly total "5 km" adds to the day, as the sheet does.
            let write = TrackerPageLog.presetWrite(t, preset, viewer: store.unitsViewer)
            let adds = write.op == .add
            guard store.logNumber(t, value: write.value, op: adds ? .add : .set, presetNote: write.presetNote).ok else { return false }
            say(adds ? "Added \(quick.label) to \(name)" : "Logged \(quick.label) for \(name)")
            return true
        case .step:
            let delta = quick.step.flatMap { toStored($0, scale: t.tracker.effectiveScale) } ?? 0
            store.stepCounter(t, delta: delta == 0 ? 1 : delta)
        case .toggle: store.tapToggle(t, entries: entries(of: t))
        case .repeat: return logAgain(t)
        case .sheet: router.openLogSheet(trackerUri: t.uri)
        case .unarchive, .support, .start, .stop, .milestone, .library: break
        }
        return false
    }

    /// The last session's rows again. A private column that can't be written
    /// here is said once, not once a row.
    private func logAgain(_ t: TrackerRef) -> Bool {
        let last = DatasetSchema.lastSession(store.entries(for: t.uri)).rows
        guard !last.isEmpty else { return false }
        let rows = RowLocks.lockedOnce(last.map { $0.value["fields"]?.arrayValue ?? [] }, store.privateInputLocks(for: t))
        for fields in rows { store.addRow(t, fields: fields.compactMap(\.objectValue).map(FieldValue.init(raw:))) }
        let sport = Workout.sportOf(t)
        say(last.count == 1 ? "Logged the same \(sport?.noun ?? "row") again"
            : "Logged the same \(last.count) \(sport?.plural ?? "rows") again")
        return true
    }

    private func say(_ words: String) { toasts.push(words, .success, ttl: .milliseconds(2500)) }

    /// The main action.
    func act(_ main: FootAction, on t: TrackerRef) {
        switch main.kind {
        case .sheet: router.openLogSheet(trackerUri: t.uri)
        case .start: clocks.start(t)
        case .stop: clocks.stop()
        case .milestone: if let id = main.milestoneId { store.toggleMilestone(t, id: id) }
        case .unarchive: store.toggleArchive(t)
        case .library: router.overlays.openLibrarySheet(t.uri)
        // `SupportButton` opens its own sheet.
        case .support, .repeat, .toggle, .step, .preset: break
        }
    }
}

extension AppRouter {
    /// `editEntry`: the log sheet on one entry, a number's by its day and
    /// anything else by its rkey.
    func editEntry(_ t: TrackerRef, _ entry: EntryRef?) {
        let rkey = t.substrate == .number ? nil : entry?.rkey
        let date = entry?.value["date"]?.stringValue
        openLogSheet(trackerUri: t.uri, date: date?.isEmpty == false ? date : nil, rkey: rkey?.isEmpty == false ? rkey : nil, edit: true)
    }
}

/// The page's view model over what the app put in the environment.
@propertyWrapper struct TrackerPageModel: DynamicProperty {
    @Environment(TrackerStore.self) private var store
    @Environment(SyncStatus.self) private var sync
    @Environment(ToastCenter.self) private var toasts
    @Environment(ClockActions.self) private var clocks
    @Environment(AppRouter.self) private var router
    @Environment(HealthDeviceStore.self) private var health: HealthDeviceStore?
    @Environment(\.storeClock) private var clock

    var wrappedValue: TrackerPageViewModel {
        TrackerPageViewModel(store: store, sync: sync, toasts: toasts, clocks: clocks, router: router, clock: clock, health: health)
    }
}
