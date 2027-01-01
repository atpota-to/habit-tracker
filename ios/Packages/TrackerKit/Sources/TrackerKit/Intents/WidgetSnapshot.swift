// What the widgets, the controls and an intent outside the app read
// (docs/ios/port/00-conventions.md §3.17; 21-appintents-siri.md §3.5, §10.3): one
// file in the App Group, written by the app whenever the store changes, and
// the only thing of the account they see.
//
// Nothing in it needs the store, a unit or a goal to be read: every figure is
// text already, in the owner's own units, from the entries a glance surface may
// show (`TrackerStore.glanceEntriesByTracker`). Signed out it names nobody.

import Foundation

public struct WidgetSnapshot: Sendable, Hashable, Codable {
    public static let currentVersion = 1

    public var version: Int
    /// The account you're in; nil signed out, and then the rest is empty.
    public var did: String?
    /// ISO 8601.
    public var writtenAt: String
    /// The local day `today` and `doneToday` are of, where the phone was then;
    /// empty for nobody.
    public var day: String
    /// Has anything of the account been read on this device? Until it has, an
    /// empty list says nothing.
    public var isRead: Bool
    /// The same of its check-ins.
    public var checkinsRead: Bool
    /// Those not archived, in the store's order.
    public var trackers: [TrackerSnapshot]
    public var folders: [FolderSnapshot]
    public var checkins: [CheckinSnapshot]
    /// Those of `trackers` done today, by id.
    public var doneToday: [String]
    public var nextCheckin: NextCheckinSnapshot?
    /// What `nextCheckin` is from now on, while nothing more is logged: soonest
    /// first, for a week. Empty with no check-in set up.
    public var checkinMoments: [CheckinMoment]
    /// Until when every check-in is paused.
    public var pausedUntil: Date?
    public var today: DayProgressSnapshot
    /// The one you are in that ends soonest.
    public var challenge: ChallengeStandingSnapshot?
    /// By tracker id: what its own widget says from each moment on, soonest
    /// first, while nothing more is logged (`GlanceFigure`). One whose figures
    /// show only in the app has none. nil in a file from before there were any.
    public var figures: [String: [GlanceFigureMoment]]?
    /// By tracker id: which of the seven days up to `day` it has something
    /// logged on, oldest first (`GlanceDay`). A project, which has no entries
    /// of its own, and one whose figures show only in the app have none. nil
    /// in a file from before there were any.
    public var loggedDays: [String: [String]]?

    public init(version: Int = WidgetSnapshot.currentVersion, did: String?, writtenAt: String, day: String = "", isRead: Bool = false, checkinsRead: Bool = false,
                trackers: [TrackerSnapshot] = [], folders: [FolderSnapshot] = [], checkins: [CheckinSnapshot] = [], doneToday: [String] = [],
                nextCheckin: NextCheckinSnapshot? = nil, checkinMoments: [CheckinMoment] = [], pausedUntil: Date? = nil,
                today: DayProgressSnapshot = DayProgressSnapshot(done: 0, total: 0, remaining: []),
                challenge: ChallengeStandingSnapshot? = nil, figures: [String: [GlanceFigureMoment]]? = nil,
                loggedDays: [String: [String]]? = nil) {
        self.version = version
        self.did = did
        self.writtenAt = writtenAt
        self.day = day
        self.isRead = isRead
        self.checkinsRead = checkinsRead
        self.trackers = trackers
        self.folders = folders
        self.checkins = checkins
        self.doneToday = doneToday
        self.nextCheckin = nextCheckin
        self.checkinMoments = checkinMoments
        self.pausedUntil = pausedUntil
        self.today = today
        self.challenge = challenge
        self.figures = figures
        self.loggedDays = loggedDays
    }

    /// The file's bytes. The same snapshot is always the same bytes.
    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(self)
    }

    /// Puts it at `StoreFiles.widgetSnapshot`, in one step.
    public func write(to url: URL) throws { try StoreFiles.replace(url, with: encoded()) }
}

extension WidgetSnapshot {
    /// Is it of `now`'s day? One from yesterday still names the trackers, and
    /// nothing in it is done today. The day it was made for is kept, not worked
    /// out from `writtenAt`: the phone may be in another zone since.
    public func isOfDay(_ now: Date, cal: JSCalendar) -> Bool { day == cal.dayKey(now) }

    /// Whether it says what `other` does. When in its day it was written
    /// doesn't count.
    public func says(whatIsIn other: WidgetSnapshot) -> Bool {
        var same = other
        same.writtenAt = writtenAt
        return same == self
    }

    /// The next check-in at `now`, however long ago this was written.
    public func nextCheckin(at now: Date) -> NextCheckinSnapshot? {
        guard let moment = checkinMoments.last(where: { $0.from <= now }) else { return nextCheckin }
        return moment.checkin
    }

    /// Is a tracker done today, as far as the app has said?
    public func isDone(_ trackerID: String, now: Date, cal: JSCalendar) -> Bool {
        isOfDay(now, cal: cal) && doneToday.contains(trackerID)
    }

    /// Today's trackers. A day the app hasn't been open on yet starts with all
    /// of them to do, but for those that fill themselves in.
    public func progress(now: Date, cal: JSCalendar) -> DayProgressSnapshot {
        if isOfDay(now, cal: cal) { return today }
        let left = Set(today.remaining.map(\.id))
        let rest = trackers.filter { !left.contains($0.id) && !$0.fillsIn && $0.substrate != .project }
        return DayProgressSnapshot(done: 0, total: today.remaining.count + rest.count, remaining: today.remaining + rest)
    }
}

/// The check-in Home's hero is about, in the words the shell has for it.
public struct NextCheckinSnapshot: Sendable, Hashable, Codable {
    public var id: String
    /// "Evening check-in".
    public var name: String
    /// "6 to go", "Next at 20:30".
    public var line: String
    /// "20:30", while it is still to come at a time of its own; nil once it can
    /// be started.
    public var time: String?
    /// The trackers it has still to ask, and all it asks.
    public var toGo: Int
    public var total: Int

    public init(id: String, name: String, line: String, time: String? = nil, toGo: Int = 0, total: Int = 0) {
        self.id = id
        self.name = name
        self.line = line
        self.time = time
        self.toGo = toGo
        self.total = total
    }

    /// nil for a check-in with no id, which nothing can open.
    public init?(_ next: NextCheckin) {
        guard let id = next.checkin.id else { return nil }
        self.init(id: id, name: next.name, line: next.text, time: next.time, toGo: next.toGo, total: next.total)
    }
}

/// What there is to start from a time on.
public struct CheckinMoment: Sendable, Hashable, Codable {
    public var from: Date
    /// nil while there is nothing to start.
    public var checkin: NextCheckinSnapshot?

    public init(from: Date, checkin: NextCheckinSnapshot?) {
        self.from = from
        self.checkin = checkin
    }
}

/// Reads the file. It answers nothing else, so it is no
/// `TrackerIntentService`.
public struct WidgetSnapshotReader: Sendable {
    private let url: URL?

    /// `StoreFiles.widgetSnapshot`; nil outside the App Group.
    public init(url: URL?) { self.url = url }

    /// nil when there is no file, when it can't be read, and for one of
    /// another version.
    public func read() -> WidgetSnapshot? {
        guard let url, let data = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: data),
              snapshot.version == WidgetSnapshot.currentVersion else { return nil }
        return snapshot
    }
}

// MARK: - Making one

extension WidgetSnapshot {
    /// What a snapshot is made from: the store as it stands.
    struct Reading {
        var did: String
        var isRead = true
        var checkinsRead = true
        var trackers: [TrackerRef] = []
        /// `glanceEntriesByTracker`.
        var entriesByTracker: [String: [EntryRef]] = [:]
        /// The areas, each with its members' order (`TrackerStore.areaMembers`).
        var areas: [(folder: FolderRef, members: AreaMembers)] = []
        var checkins: CheckinsValue?
        var moments: [CheckinMoment] = []
        /// `HealthDeviceStore`'s entries, by tracker URI.
        var health: [String: HealthDeviceEntry] = [:]
        var challenge: ChallengeStandingSnapshot?
        /// Whether the private parts of form rows are read (P8.3): a figure
        /// over a private column waits for them, as the page's head does.
        var partsState = PartsState()
        var viewer: UnitsViewer
        var now: Date
        var cal: JSCalendar
        var locale = Locale(identifier: "en_US")
    }

    static func build(_ r: Reading, _ memory: GlanceMemory = GlanceMemory()) -> WidgetSnapshot {
        // Those that take a log: neither archived nor past the free limit.
        let live = r.trackers.filter { !$0.isReadOnly }
        let mood = moodTracker(live)?.uri, key = r.cal.dayKey(r.now)
        /// The first of the seven days a widget's week shows, and the first
        /// day read: that one, or an earlier one what is next goes by.
        let weekStart = CheckinModel(cal: r.cal).addDays(key, -6) ?? key
        let since = Swift.min(NextCheckinReader.since(r.now, cal: r.cal), weekStart)
        func snapshot(_ t: TrackerRef) -> TrackerSnapshot {
            memory.snapshot(t, device: r.health[t.uri], isMood: t.uri == mood, viewer: r.viewer)
        }
        /// Its last entry of the day.
        func last(_ uri: String) -> EntryRef? { memory.days(of: uri, r.entriesByTracker[uri], since: since)[key] }
        let today = HomeModel.todayTrackers(r.trackers, r.checkins, device: { r.health[$0] }, hasEntry: { last($0) != nil })
        let asked = CheckinModel.byUri(CheckinModel.askable(live, health: r.health))
        let turns = GlanceFigure.turns(after: r.now, cal: r.cal)
        /// Which of the week's days a tracker has something logged on.
        func logged(_ t: TrackerRef) -> [String]? {
            guard t.substrate != .project, !snapshot(t).figuresInApp else { return nil }
            return memory.days(of: t.uri, r.entriesByTracker[t.uri], since: since)
                .filter { $0.key >= weekStart && isDone(t, $0.value) }.keys.sorted()
        }
        /// The head of its page at each turn. A project's is read afresh: it
        /// follows the trackers its steps link.
        func figures(_ t: TrackerRef) -> [GlanceFigureMoment]? {
            guard !snapshot(t).figuresInApp else { return nil }
            let entries = r.entriesByTracker[t.uri] ?? []
            func make() -> [GlanceFigureMoment] {
                GlanceFigure.moments(at: turns, now: r.now) { at in
                    let links = t.substrate == .project
                        ? ProjectContext(trackers: r.trackers, entriesByTracker: r.entriesByTracker, now: at, partsState: r.partsState)
                        : ProjectContext(trackers: [], entriesByTracker: [:], now: at, partsState: r.partsState)
                    return GlanceFigure(TrackerPage.heroModel(t, entries, now: at, cal: r.cal, locale: r.locale, context: links, viewer: r.viewer))
                }
            }
            if t.substrate == .project { return make() }
            return memory.figures(of: t, entries, device: r.health[t.uri], parts: r.partsState, viewer: r.viewer, locale: r.locale, day: key, make)
        }
        return WidgetSnapshot(
            did: r.did, writtenAt: ISOTime.string(r.now), day: key, isRead: r.isRead, checkinsRead: r.checkinsRead, trackers: live.map(snapshot),
            folders: r.areas.map { FolderSnapshot($0.folder, $0.members) },
            checkins: (r.checkins?.checkins ?? []).compactMap { CheckinSnapshot($0, trackers: asked, cal: r.cal) },
            doneToday: live.filter { t in last(t.uri).map { isDone(t, $0) } ?? false }.map(\.uri),
            nextCheckin: r.moments.first?.checkin, checkinMoments: r.moments,
            pausedUntil: JSDate.parse(r.checkins?.pausedUntil, cal: r.cal),
            today: DayProgressSnapshot(done: today.done.count, total: today.all.count, remaining: today.todo.map(snapshot)),
            challenge: r.challenge,
            figures: Dictionary(live.compactMap { t in figures(t).map { (t.uri, $0) } }) { first, _ in first },
            loggedDays: Dictionary(live.compactMap { t in logged(t).map { (t.uri, $0) } }) { first, _ in first })
    }

    /// Does a day's last entry say it was done? Anything logged does, but for a
    /// yes or no that says no.
    private static func isDone(_ t: TrackerRef, _ last: EntryRef) -> Bool {
        t.tracker.inputMethod != .toggle || last.dayValue.value ?? 0 >= 1
    }

    /// The tracker "Rate my mood" means: the first rating drawn as a mood is.
    static func moodTracker(_ trackers: [TrackerRef]) -> TrackerRef? {
        trackers.first { $0.tracker.inputMethod == .rating && TrackerGlyph.name(for: $0) == .mood }
    }
}

extension TrackerSnapshot {
    /// - Parameters:
    ///   - device: its entry in `HealthDeviceStore`.
    ///   - viewer: the account's own, whose pin and system `unit` is read in.
    init(_ t: TrackerRef, device: HealthDeviceEntry?, isMood: Bool, viewer: UnitsViewer) {
        let tracker = t.tracker, holder = FigureHolder(t)
        func words(_ value: JSONValue?) -> [String] { (value?.arrayValue ?? []).compactMap(\.stringValue) }
        let unit = Figures.figureUnit(holder, viewer: viewer)
        let description = JSText.trim(t.value["description"]?.stringValue ?? "")
        let rating = tracker.inputMethod == .rating ? tracker.rating : nil
        let lo = rating?.min ?? 1, hi = rating?.max ?? 5
        let link = HealthGate.effectiveLink(record: tracker.health, device: device)
        let fillsIn = Connections.logsItself(t, link: link?.link)
        self.init(id: t.uri, name: tracker.name, substrate: t.substrate ?? .number,
                  inputMethod: t.value["inputMethod"]?.stringValue, unit: unit.isEmpty ? nil : unit,
                  dimension: Units.measureOf(holder)?.dimension.rawValue, scale: Figures.recordScale(holder),
                  entryMode: t.substrate == .dataset ? (Workout.isWorkout(t) ? "workout" : "generic") : nil,
                  sport: Workout.storedSportOf(t),
                  ratingRange: tracker.inputMethod == .rating && lo <= hi ? lo ... hi : nil,
                  categories: t.substrate == .time ? words(t.value["categories"]) : [],
                  vocabulary: t.substrate == .list ? words(t.value["vocabulary"]) : [],
                  summary: description.isEmpty ? nil : description, labelID: TrackerLabels.colorIdOf(t),
                  glyph: TrackerGlyph.name(for: t), emoji: TrackerGlyph.emoji(for: t), inSpace: FieldPrivacy.inSpace(t), inGroupSpace: HealthRepo(tracker: t) == .groupSpace,
                  isConnected: fillsIn && !HealthGate.takesInput(t, device: device), fillsIn: fillsIn,
                  isArchived: t.isReadOnly, isMood: isMood,
                  figuresInApp: !HealthGate.onGlanceSurfaces(link: link?.link, source: link?.source))
    }
}

extension FolderSnapshot {
    init(_ folder: FolderRef, _ members: AreaMembers) {
        self.init(id: folder.uri, name: folder.value["name"]?.stringValue ?? "",
                  memberIDs: members.members.filter { $0.kind != .challenge }.map(\.uri), reading: Areas.areaReading(members))
    }
}

extension CheckinSnapshot {
    /// nil for one with no id. It counts those of `trackers`, the ones a
    /// check-in can ask, that it does.
    init?(_ checkin: CheckinDef, trackers: [String: TrackerRef], cal: JSCalendar) {
        guard let id = checkin.id else { return nil }
        let asked = CheckinModel(cal: cal).progressFor(checkin, occurrence: nil, trackers: trackers, entriesByTracker: [:], later: [], day: nil)
        self.init(id: id, name: checkin.name ?? "", trackerCount: asked.total)
    }
}
