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
    /// Those not archived, in the store's order.
    public var trackers: [TrackerSnapshot]
    public var folders: [FolderSnapshot]
    public var checkins: [CheckinSnapshot]
    /// Those of `trackers` done today, by id.
    public var doneToday: [String]
    public var nextCheckin: NextCheckinSnapshot?
    public var today: DayProgressSnapshot
    /// The one you are in that ends soonest.
    public var challenge: ChallengeStandingSnapshot?

    public init(version: Int = WidgetSnapshot.currentVersion, did: String?, writtenAt: String, trackers: [TrackerSnapshot] = [],
                folders: [FolderSnapshot] = [], checkins: [CheckinSnapshot] = [], doneToday: [String] = [],
                nextCheckin: NextCheckinSnapshot? = nil,
                today: DayProgressSnapshot = DayProgressSnapshot(done: 0, total: 0, remaining: []),
                challenge: ChallengeStandingSnapshot? = nil) {
        self.version = version
        self.did = did
        self.writtenAt = writtenAt
        self.trackers = trackers
        self.folders = folders
        self.checkins = checkins
        self.doneToday = doneToday
        self.nextCheckin = nextCheckin
        self.today = today
        self.challenge = challenge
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
    /// Was it written on `now`'s day? One from yesterday still names the
    /// trackers, and nothing in it is done today.
    public func isOfDay(_ now: Date, cal: JSCalendar) -> Bool {
        JSDate.parse(writtenAt, cal: cal).map { cal.dayKey($0) == cal.dayKey(now) } ?? false
    }

    /// Whether it says what `other` does. When it was written only counts by
    /// its day.
    public func says(whatIsIn other: WidgetSnapshot, cal: JSCalendar) -> Bool {
        var same = other
        same.writtenAt = writtenAt
        return same == self && (JSDate.parse(other.writtenAt, cal: cal).map { isOfDay($0, cal: cal) } ?? false)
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
    /// Its next times, soonest first, for a timeline to be drawn again at.
    public var slots: [Date]

    public init(id: String, name: String, line: String, slots: [Date]) {
        self.id = id
        self.name = name
        self.line = line
        self.slots = slots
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
        var trackers: [TrackerRef] = []
        /// `glanceEntriesByTracker`.
        var entriesByTracker: [String: [EntryRef]] = [:]
        /// The areas, each with its members' order (`TrackerStore.areaMembers`).
        var areas: [(folder: FolderRef, members: AreaMembers)] = []
        var checkins: CheckinsValue?
        var next: NextCheckin?
        /// `HealthDeviceStore`'s entries, by tracker URI.
        var health: [String: HealthDeviceEntry] = [:]
        /// A check-in's times on this device.
        var times: (_ checkin: String) -> CheckinDevice? = { _ in nil }
        var occurrences: [OccurrenceRecord] = []
        var challenge: ChallengeStandingSnapshot?
        var viewer: UnitsViewer
        var now: Date
        var cal: JSCalendar
    }

    /// The most times a snapshot names of the next check-in.
    static let slotLimit = 8

    static func build(_ r: Reading) -> WidgetSnapshot {
        let live = r.trackers.filter { !$0.tracker.isArchived }
        let mood = moodTracker(live)?.uri
        func snapshot(_ t: TrackerRef) -> TrackerSnapshot {
            TrackerSnapshot(t, device: r.health[t.uri], isMood: t.uri == mood, viewer: r.viewer)
        }
        let today = HomeModel.todayTrackers(trackers: r.trackers, entriesByTracker: r.entriesByTracker, config: r.checkins, now: r.now,
                                            cal: r.cal) { r.health[$0] }
        let key = r.cal.dayKey(r.now)
        return WidgetSnapshot(
            did: r.did, writtenAt: ISOTime.string(r.now), trackers: live.map(snapshot),
            folders: r.areas.map { FolderSnapshot($0.folder, $0.members) },
            checkins: (r.checkins?.checkins ?? []).compactMap { CheckinSnapshot($0, trackers: live, health: r.health, cal: r.cal) },
            doneToday: live.filter { isDone($0, r.entriesByTracker[$0.uri] ?? [], key) }.map(\.uri),
            nextCheckin: r.next.flatMap { next in
                next.checkin.id.map { NextCheckinSnapshot(id: $0, name: next.name, line: next.text, slots: slots(of: next.checkin, r)) }
            },
            today: DayProgressSnapshot(done: today.done.count, total: today.all.count, remaining: today.todo.map(snapshot)),
            challenge: r.challenge)
    }

    /// Has it been done on `day`? Anything logged is, but for a yes or no
    /// that says no.
    private static func isDone(_ t: TrackerRef, _ entries: [EntryRef], _ day: String) -> Bool {
        guard let last = entries.last(where: { $0.value["date"]?.stringValue == day }) else { return false }
        return t.tracker.inputMethod != .toggle || last.dayValue.value ?? 0 >= 1
    }

    /// The next times of a check-in, as far as Home looks ahead.
    private static func slots(of checkin: CheckinDef, _ r: Reading) -> [Date] {
        let model = CheckinModel(cal: r.cal), today = r.cal.dayKey(r.now)
        let options = CheckinOptions(pausedUntil: r.checkins?.pausedUntil, pauses: r.checkins?.pauses)
        var out: [Date] = []
        for ahead in 0 ... 14 where out.count < slotLimit {
            guard let day = model.addDays(today, Double(ahead)) else { break }
            out += model.occurrenceStates(checkin, device: checkin.id.flatMap(r.times), records: r.occurrences, day: day, now: r.now,
                                          opts: options)
                .filter { $0.state == .upcoming }.compactMap(\.slot.at)
        }
        return Array(out.sorted().prefix(slotLimit))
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
                  inSpace: FieldPrivacy.inSpace(t), inGroupSpace: HealthRepo(tracker: t) == .groupSpace,
                  isConnected: fillsIn && !HealthGate.takesInput(t, device: device), fillsIn: fillsIn,
                  isArchived: tracker.isArchived, isMood: isMood,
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
    /// nil for one with no id. It counts the trackers it can ask.
    init?(_ checkin: CheckinDef, trackers: [TrackerRef], health: [String: HealthDeviceEntry], cal: JSCalendar) {
        guard let id = checkin.id else { return nil }
        let asked = CheckinModel(cal: cal).progressFor(checkin, occurrence: nil, trackers: CheckinModel.askable(trackers, health: health),
                                                       entriesByTracker: [:], later: [], day: nil)
        self.init(id: id, name: checkin.name ?? "", trackerCount: asked.total)
    }
}
