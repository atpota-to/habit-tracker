// Home as one screen (docs/ios/port/11-screens-home-checkin.md §3.1 to §3.5;
// `src/hooks/useHomeModel.js`, `src/screens/home/Home.jsx`, `HomeCheckins.jsx`):
// everything it shows at a moment, worked out once from what the store and this
// device hold, and which of its states it is in. What each part says is
// `HomeModel`'s.

import Foundation

/// What Home is worked out from (`useHomeModel`'s `base`).
public struct HomeFacts: Sendable, Equatable {
    public var config: CheckinsValue?
    public var records: [OccurrenceRecord]
    public var trackers: [TrackerRef]
    public var entriesByTracker: [String: [EntryRef]]
    /// This device's settings for each check-in, by id.
    public var devices: [String: CheckinDevice]
    /// What this device put off, by "<check-in>|<day>" (`CheckinDeviceStore.later`).
    public var later: [String: [String]]
    /// The occurrences this device let go (`HomeLetGo.letGoKey`).
    public var letGo: Set<String>
    /// The check-ins whose reminder can reach this device now (C-12). A switch
    /// left on where notifications were turned off promises nothing.
    public var reminding: Set<String>
    /// This device's Health links, by tracker URI.
    public var health: [String: HealthDeviceEntry]
    public var running: RunningClock?
    public var partsState: PartsState
    public var now: Date
    public var cal: JSCalendar
    public var locale: Locale
    public var viewer: UnitsViewer
    /// The trackers a Focus shows, by URI; nil for every one. A check-in asks
    /// for all of its own whatever the Focus.
    public var shown: Set<String>?

    public init(config: CheckinsValue? = nil, records: [OccurrenceRecord] = [], trackers: [TrackerRef] = [],
                entriesByTracker: [String: [EntryRef]] = [:], devices: [String: CheckinDevice] = [:], later: [String: [String]] = [:],
                letGo: Set<String> = [], reminding: Set<String> = [], health: [String: HealthDeviceEntry] = [:],
                running: RunningClock? = nil, partsState: PartsState = PartsState(), now: Date, cal: JSCalendar, locale: Locale,
                viewer: UnitsViewer, shown: Set<String>? = nil) {
        self.config = config
        self.records = records
        self.trackers = trackers
        self.entriesByTracker = entriesByTracker
        self.devices = devices
        self.later = later
        self.letGo = letGo
        self.reminding = reminding
        self.health = health
        self.running = running
        self.partsState = partsState
        self.now = now
        self.cal = cal
        self.locale = locale
        self.viewer = viewer
        self.shown = shown
    }

    /// Those Home lists and reads.
    var listed: [TrackerRef] { shown.map { shown in trackers.filter { shown.contains($0.uri) } } ?? trackers }

    /// The devices as the words read them: a reminder that can't come is off.
    var remindingDevices: [String: CheckinDevice] {
        var out = devices
        for (id, device) in devices where device.remind == true && !reminding.contains(id) { out[id]?.remind = false }
        return out
    }
}

/// How many trackers are live, put away, and live but projects.
public struct HomeCounts: Sendable, Hashable {
    public var live = 0
    public var archived = 0
    /// The live projects' names.
    public var projects: [String] = []

    public init(live: Int = 0, archived: Int = 0, projects: [String] = []) {
        self.live = live
        self.archived = archived
        self.projects = projects
    }

    /// `countsOf(trackers)`.
    public init(_ trackers: [TrackerRef]) {
        for t in trackers {
            if jsTruthy(t.value["archivedAt"]) {
                archived += 1
            } else {
                live += 1
                if t.substrate == .project { projects.append(t.tracker.name.isEmpty ? "Untitled" : t.tracker.name) }
            }
        }
    }

    /// Nothing live but projects, which aren't logged in one tap: Home points
    /// to them.
    public var projectsOnly: Bool { live > 0 && live == projects.count }
}

/// What Home has to show: the day, or the reason there is none (§3.3). The
/// first that holds, in this order.
public enum HomeStage: Sendable, Hashable {
    /// The first load failed. Offline, a try again could only fail.
    case failed(offline: Bool)
    case loading
    /// Offline, on a device that has never read the account: the trackers may
    /// well exist.
    case notReadYet
    /// Every tracker is put away.
    case archived(Int)
    case firstDay
    case day

    /// - Parameters:
    ///   - loadedBefore: this device has read the account: a load this session,
    ///     or the one its snapshot was saved after.
    public init(status: LoadStatus, counts: HomeCounts, loadedBefore: Bool, online: Bool) {
        self = switch status {
        case .error: .failed(offline: !online)
        case .loading, .idle: .loading
        case .ready where counts.live > 0: .day
        case .ready where counts.archived > 0: .archived(counts.archived)
        case .ready: !loadedBefore && !online ? .notReadYet : .firstDay
        }
    }

    /// The account has been read, so an empty list of follows means nobody is
    /// followed: only then are friends and the challenge shown.
    public var isSettled: Bool {
        switch self {
        case .failed, .loading, .notReadYet: false
        case .archived, .firstDay, .day: true
        }
    }
}

/// One of today's trackers and what its row says and does.
public struct HomeTodayRow: Sendable, Hashable, Identifiable {
    public var tracker: TrackerRef
    public var name: String
    public var subtitle: String
    /// nil for one that takes no tap from a row.
    public var action: OneTapAction?

    public var id: String { tracker.uri }

    public init(tracker: TrackerRef, name: String, subtitle: String, action: OneTapAction?) {
        self.tracker = tracker
        self.name = name
        self.subtitle = subtitle
        self.action = action
    }
}

/// Today's trackers as Home lists them.
public struct HomeTodayLists: Sendable, Hashable {
    public var todo: [HomeTodayRow]
    public var done: [HomeTodayRow]
    /// "Resting pulse is in a private space."; "" with none in one.
    public var spaceSentence: String

    public init(todo: [HomeTodayRow] = [], done: [HomeTodayRow] = [], spaceSentence: String = "") {
        self.todo = todo
        self.done = done
        self.spaceSentence = spaceSentence
    }

    public var isEmpty: Bool { todo.isEmpty && done.isEmpty }
}

/// Everything Home shows of the day.
public struct HomeDay: Sendable, Hashable {
    /// The phone's column, or the iPad's two: the week is a ledger there, so
    /// neither "So far today" nor "A new week" is drawn.
    public enum Layout: Sendable, Hashable { case phone, wide }

    public var checkins: HomeCheckins
    /// Without a check-in to do, today's trackers each take one tap (D-15):
    /// what is logged and what isn't. Empty with one.
    public var today: TodaySplit
    /// The rows of `today`, by tracker URI.
    public var rows: [String: HomeTodayRow]
    /// "So far today", beside a check-in to do; the phone's.
    public var soFar: [SoFarRow]
    /// Mondays; the phone's.
    public var newWeek: [SoFarRow]
    /// The iPad's.
    public var ledger: WeekLedger?

    public init(checkins: HomeCheckins = HomeCheckins(), today: TodaySplit = TodaySplit(), rows: [String: HomeTodayRow] = [:],
                soFar: [SoFarRow] = [], newWeek: [SoFarRow] = [], ledger: WeekLedger? = nil) {
        self.checkins = checkins
        self.today = today
        self.rows = rows
        self.soFar = soFar
        self.newWeek = newWeek
        self.ledger = ledger
    }

    /// `useHomeModel()`, with only what `layout` draws.
    public init(_ f: HomeFacts, layout: Layout) {
        let checkins = HomeModel.homeCheckins(f.config, devices: .map(f.remindingDevices), records: f.records, trackers: f.trackers,
                                              health: f.health, entriesByTracker: f.entriesByTracker,
                                              laterFor: { [later = f.later] in later["\($0)|\($1)"] ?? [] },
                                              letGo: f.letGo, remindersLive: true, now: f.now, cal: f.cal)
        self.init(checkins: checkins)
        if layout == .wide {
            let order = ([checkins.hero, checkins.upcoming] + checkins.others).compactMap { $0?.id }
            ledger = HomeModel.weekLedger(trackers: f.listed, ofArea: f.shown != nil, entriesByTracker: f.entriesByTracker, config: f.config, order: order,
                                          pending: checkins.pending, pendingWord: checkins.pendingWord, now: f.now, cal: f.cal,
                                          partsState: f.partsState, locale: f.locale, viewer: f.viewer)
        } else {
            newWeek = HomeModel.newWeekReadings(trackers: f.listed, entriesByTracker: f.entriesByTracker, config: f.config, now: f.now,
                                                cal: f.cal, partsState: f.partsState, locale: f.locale, viewer: f.viewer)
        }
        if checkins.hero == nil {
            today = HomeModel.todayTrackers(trackers: f.listed, entriesByTracker: f.entriesByTracker, config: f.config, now: f.now,
                                            cal: f.cal) { f.health[$0] }
            // The ledger's footnote says who sees what, so the rows don't repeat it.
            let offProfile = ledger?.isEmpty ?? true
            let ctx = ProjectContext(trackers: f.trackers, entriesByTracker: f.entriesByTracker, partsState: f.partsState)
            rows = Dictionary(today.all.map { t in
                let entries = f.entriesByTracker[t.uri] ?? []
                return (t.uri, HomeTodayRow(
                    tracker: t, name: t.tracker.name.isEmpty ? "Untitled" : t.tracker.name,
                    subtitle: HomeModel.trackerSubtitle(t, entries, now: f.now, ctx: ctx, offProfile: offProfile, device: f.health[t.uri],
                                                        viewer: f.viewer, cal: f.cal, locale: f.locale),
                    action: OneTap.action(for: t, entries: entries, running: f.running, device: f.health[t.uri], now: f.now, cal: f.cal,
                                          locale: f.locale)))
            }) { first, _ in first }
        } else if layout == .phone {
            soFar = HomeModel.soFarToday(trackers: f.listed, entriesByTracker: f.entriesByTracker, config: f.config,
                                         pending: checkins.pending, now: f.now, cal: f.cal, partsState: f.partsState, locale: f.locale,
                                         viewer: f.viewer)
        }
    }

    /// Today's lists during one visit (`HomeModel.steadySplit`): `pins` are the
    /// rows pressed, each kept in the list it was in.
    public func lists(pins: [String: TodayList]) -> HomeTodayLists {
        let split = HomeModel.steadySplit(today, pins: pins)
        let spaced = (split.todo + split.done).filter(TrackerPage.inSpace).map { rows[$0.uri]?.name ?? "" }
        return HomeTodayLists(todo: split.todo.compactMap { rows[$0.uri] }, done: split.done.compactMap { rows[$0.uri] },
                              spaceSentence: HomeModel.spaceSentence(spaced))
    }

    /// One of today's trackers is in a space, so the list says once that a
    /// space isn't encrypted.
    public var saysNotEncrypted: Bool { today.all.contains(where: TrackerPage.inSpace) }
}

public extension HomeCheckins {
    /// The dark card's: the hero, or the next one when it is today's and can
    /// start early. Space starts it.
    var lead: DescribedCheckin? { hero ?? upcoming.flatMap { $0.today && $0.startable ? $0 : nil } }

    /// The next one as a quiet card: another day's, or one that can't start
    /// early.
    var later: DescribedCheckin? { lead == nil ? upcoming : nil }

    /// Nothing is next, for every check-in is paused.
    var saysPaused: Bool { lead == nil && upcoming == nil && allPaused }
}

public extension DescribedCheckin {
    /// The quiet card's line: "Tomorrow at 07:00 · 2 trackers".
    var laterLine: String { "\(headline ?? "") · \(HomeModel.pageCount(toGo, "tracker", "trackers"))" }

    /// The occurrence Start opens it on: last night's; nil works out which is
    /// due itself (`startCheckin`).
    var startRkey: String? { catchUp ? rkey : nil }
}

public extension HomeModel {
    /// `letGoWords(cu)`: "Let Water, Run and Mood go". A word joiner after
    /// each hyphen keeps "check-in" on one line in the toast.
    static func letGoWords(_ cu: CatchUpCardModel) -> String {
        if (1...3).contains(cu.names.count) { return "Let \(listWords(cu.names)) go" }
        var name = String.UnicodeScalarView()
        for scalar in GoalText.jsLowerCase(cu.name.isEmpty ? "check-in" : cu.name).unicodeScalars {
            name.append(scalar)
            if scalar == "-" { name.append("\u{2060}") }
        }
        return "Let last night’s \(String(name)) go"
    }

    /// Under "Your projects": "Garden, Book and Shed · on Trackers", or how
    /// many past three.
    static func projectsLine(_ names: [String]) -> String {
        "\(names.count <= 3 ? listWords(names) : "\(names.count) projects") · on Trackers"
    }
}
