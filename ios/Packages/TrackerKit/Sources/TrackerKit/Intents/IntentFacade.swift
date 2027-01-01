// What Siri, Shortcuts, Spotlight, the widgets and the controls know of the
// account, and what they ask of it (docs/ios/port/21-appintents-siri.md §3.5,
// §3.6; 00-conventions.md §3.17). The app's own service answers over the
// store; a widget's, over `WidgetSnapshot`.
//
// GLANCE SURFACES. All of this can be read without unlocking, so a figure is
// here only as text the app has already worded, in the reader's own unit, and
// never one of a tracker whose `figuresInApp` is true.
//
// Each struct has a public initializer written out: the app builds them.

import Foundation

public struct TrackerSnapshot: Sendable, Hashable, Codable, Identifiable {
    /// The tracker's AT-URI.
    public var id: String
    public var name: String
    public var substrate: Substrate
    /// `toggle`, `counter`, `value`, `rating`, `clock`, `note`, `composer`,
    /// `choice`, `form`, `scorecard`; as stored, so one this build doesn't know
    /// stays itself.
    public var inputMethod: String?
    /// The unit its owner reads: the one they pinned, else their system's
    /// ("mi"), never the base unit a measured record holds. A free-text unit
    /// ("glasses") as it is.
    public var unit: String?
    /// A `Dimension` id for one that measures.
    public var dimension: String?
    /// The decimals its stored figures hold.
    public var scale: Int
    /// A form's: `generic` or `workout`.
    public var entryMode: String?
    /// A workout's stored sport.
    public var sport: String?
    public var ratingRange: ClosedRange<Int>?
    /// A time tracker's.
    public var categories: [String]
    /// A list's, when it is a choice.
    public var vocabulary: [String]
    /// Its description.
    public var summary: String?
    public var labelID: TrackerLabel
    public var glyph: GlyphName
    /// The emoji it wears (D-37); nil in a snapshot written before there was
    /// one, where `mark` falls back to its glyph's stand-in.
    public var emoji: String?
    /// Kept in a private space, the account's own or a group's.
    public var inSpace: Bool
    public var inGroupSpace: Bool
    /// It logs itself, from another app or from Apple Health: a hand log is
    /// refused.
    public var isConnected: Bool
    /// It fills in, whether or not it takes a hand log too: nothing to do about
    /// it today.
    public var fillsIn: Bool
    /// It takes no log: archived, or past the free limit (D-43).
    public var isArchived: Bool
    public var isMood: Bool
    /// Its Apple Health figures show only in the app (25 §3.6, C-85).
    public var figuresInApp: Bool

    public init(id: String, name: String, substrate: Substrate, inputMethod: String? = nil, unit: String? = nil,
                dimension: String? = nil, scale: Int = 0, entryMode: String? = nil, sport: String? = nil,
                ratingRange: ClosedRange<Int>? = nil, categories: [String] = [], vocabulary: [String] = [],
                summary: String? = nil, labelID: TrackerLabel = .grey, glyph: GlyphName = .amount, emoji: String? = nil, inSpace: Bool = false,
                inGroupSpace: Bool = false, isConnected: Bool = false, fillsIn: Bool = false, isArchived: Bool = false, isMood: Bool = false,
                figuresInApp: Bool = false) {
        self.id = id
        self.name = name
        self.substrate = substrate
        self.inputMethod = inputMethod
        self.unit = unit
        self.dimension = dimension
        self.scale = scale
        self.entryMode = entryMode
        self.sport = sport
        self.ratingRange = ratingRange
        self.categories = categories
        self.vocabulary = vocabulary
        self.summary = summary
        self.labelID = labelID
        self.glyph = glyph
        self.emoji = emoji
        self.inSpace = inSpace
        self.inGroupSpace = inGroupSpace
        self.isConnected = isConnected
        self.fillsIn = fillsIn || isConnected
        self.isArchived = isArchived
        self.isMood = isMood
        self.figuresInApp = figuresInApp
    }

    /// The emoji a widget draws for it.
    public var mark: String { emoji.flatMap { $0.isEmpty ? nil : $0 } ?? TrackerGlyph.emoji(glyph) }

    /// A yes or no logged by hand: one tap does it, wherever it is drawn.
    public var isHabit: Bool { substrate == .number && inputMethod == InputMethod.toggle.rawValue && !isConnected && !isArchived }
}

public struct CheckinSnapshot: Sendable, Hashable, Codable, Identifiable {
    public var id: String
    /// "Evening", as the account named it.
    public var name: String
    public var trackerCount: Int

    public init(id: String, name: String, trackerCount: Int) {
        self.id = id
        self.name = name
        self.trackerCount = trackerCount
    }
}

/// An area. The code says folder, as its record does.
public struct FolderSnapshot: Sendable, Hashable, Codable, Identifiable {
    public var id: String
    public var name: String
    /// Its trackers in its own order, private ones too: this never leaves the
    /// device.
    public var memberIDs: [String]
    /// "5 trackers and 1 challenge", "No trackers yet"; "" when all it holds is
    /// private and isn't here.
    public var reading: String

    public init(id: String, name: String, memberIDs: [String], reading: String) {
        self.id = id
        self.name = name
        self.memberIDs = memberIDs
        self.reading = reading
    }
}

/// What `logNumber` recorded.
public struct LoggedNumber: Sendable, Hashable, Codable {
    /// The figure as it was given, in `unit`.
    public var value: Double
    public var unit: String?
    /// The integer the entry holds.
    public var stored: Int
    /// "5 km", "2 glasses", "2".
    public var text: String

    public init(value: Double, unit: String?, stored: Int, text: String) {
        self.value = value
        self.unit = unit
        self.stored = stored
        self.text = text
    }
}

/// What `logWorkout` or `logRow` recorded.
public struct LoggedRow: Sendable, Hashable, Codable {
    public var trackerName: String
    /// "run", "row".
    public var noun: String
    /// "10.2 km · 52:10 · 5:07 /km", "Squat · 3 · 8 · 82.5 kg".
    public var line: String

    public init(trackerName: String, noun: String, line: String) {
        self.trackerName = trackerName
        self.noun = noun
        self.line = line
    }
}

public struct RunningClockSnapshot: Sendable, Hashable, Codable {
    public var trackerID: String
    public var trackerName: String
    public var category: String?
    public var startedAt: Date
    public var labelID: TrackerLabel

    public init(trackerID: String, trackerName: String, category: String?, startedAt: Date, labelID: TrackerLabel) {
        self.trackerID = trackerID
        self.trackerName = trackerName
        self.category = category
        self.startedAt = startedAt
        self.labelID = labelID
    }
}

public struct SessionSnapshot: Sendable, Hashable, Codable {
    public var trackerName: String
    public var seconds: Int
    public var category: String?

    public init(trackerName: String, seconds: Int, category: String?) {
        self.trackerName = trackerName
        self.seconds = seconds
        self.category = category
    }
}

/// A clock started, and the one it stopped.
public struct ClockChange: Sendable, Hashable, Codable {
    public var started: RunningClockSnapshot
    public var stoppedPrevious: SessionSnapshot?
    /// The account it started in, whose Live Activity it is.
    public var accountDID: String

    public init(started: RunningClockSnapshot, stoppedPrevious: SessionSnapshot?, accountDID: String) {
        self.started = started
        self.stoppedPrevious = stoppedPrevious
        self.accountDID = accountDID
    }
}

/// A day of a yes or no tracker as it was before `setDone` changed it.
public struct DayBefore: Sendable, Hashable {
    public var trackerID: String
    public var day: Date
    public var isDone: Bool
    /// What it held, a "No" or a note included; nil for nothing, and where that
    /// isn't known.
    public var entry: RepoRecord?

    public init(trackerID: String, day: Date, isDone: Bool, entry: RepoRecord? = nil) {
        self.trackerID = trackerID
        self.day = day
        self.isDone = isDone
        self.entry = entry
    }
}

/// A tracker's streak, in the periods its goal counts.
public struct StreakReading: Sendable, Hashable, Codable {
    public var count: Int
    /// "day", "week", "month".
    public var period: String

    public init(count: Int, period: String = "day") {
        self.count = count
        self.period = period
    }

    /// "12 days"; nil with none going.
    public var words: String? { count > 0 ? JSFormat.pluralize(count, period) : nil }
}

/// Today's trackers, as Home counts them.
public struct DayProgressSnapshot: Sendable, Hashable, Codable {
    public var done: Int
    public var total: Int
    /// The ones with nothing today yet, in Home's order.
    public var remaining: [TrackerSnapshot]

    public init(done: Int, total: Int, remaining: [TrackerSnapshot]) {
        self.done = done
        self.total = total
        self.remaining = remaining
    }
}

public struct ChallengeSnapshot: Sendable, Hashable, Codable, Identifiable {
    /// The challenge's AT-URI.
    public var id: String
    public var name: String
    public var ruleLine: String

    public init(id: String, name: String, ruleLine: String) {
        self.id = id
        self.name = name
        self.ruleLine = ruleLine
    }
}

/// Where the account stands in a challenge. Ranks and figures, never who else
/// is in it.
public struct ChallengeStandingSnapshot: Sendable, Hashable, Codable {
    public var challenge: ChallengeSnapshot
    /// On a board; nil where only your own reading is known.
    public var rank: Int?
    public var of: Int?
    /// On a board "47.6 km", else "47.6 of 100 km"; "" with nothing to read.
    public var figure: String
    /// "4.4 km to 2nd".
    public var gapLine: String?
    /// "Starts Sunday 1 November", for one that hasn't.
    public var startsLine: String?
    public var endsAt: Date?
    /// Its first and last day, "2026-10-01". It runs all of both.
    public var startsOn: String?
    public var endsOn: String?
    /// The colour it is drawn in.
    public var labelID: TrackerLabel
    /// Your own progress as it was then, "47.6 of 100 km": what a place is
    /// good for.
    public var own: String?

    public init(challenge: ChallengeSnapshot, rank: Int? = nil, of: Int? = nil, figure: String, gapLine: String? = nil,
                startsLine: String? = nil, endsAt: Date? = nil, startsOn: String? = nil, endsOn: String? = nil, labelID: TrackerLabel = .grey,
                own: String? = nil) {
        self.challenge = challenge
        self.rank = rank
        self.of = of
        self.figure = figure
        self.gapLine = gapLine
        self.startsLine = startsLine
        self.endsAt = endsAt
        self.startsOn = startsOn
        self.endsOn = endsOn
        self.labelID = labelID
        self.own = own
    }
}

/// The whole account as a file.
public struct AccountExport: Sendable {
    public var file: ExportFile
    /// What it lacks, in Your data's words; nil when it is whole.
    public var note: String?

    public init(file: ExportFile, note: String? = nil) {
        self.file = file
        self.note = note
    }
}

/// What every intent, entity query, widget and control asks, of the account
/// you're in and no other. A write returns once this device has it; it is sent
/// later.
///
/// With nobody signed in the lists are empty and everything else throws, and an
/// id of another account's record never resolves.
public protocol TrackerIntentService: Sendable {
    /// The account you're in; nil signed out.
    func accountDID() async -> String?

    /// Those not archived.
    func trackers() async throws -> [TrackerSnapshot]
    /// Those of `ids` the account has, in their order, archived ones too.
    func trackers(ids: [String]) async throws -> [TrackerSnapshot]
    func folders() async throws -> [FolderSnapshot]
    func checkins() async throws -> [CheckinSnapshot]
    func nextCheckin(now: Date) async throws -> CheckinSnapshot?

    /// `value` is in `unit`, or with none in the reader's (`TrackerSnapshot.unit`).
    func logNumber(trackerID: String, value: Double, unit: String?, day: Date) async throws -> LoggedNumber
    /// Only the app's own: a row may hold a private figure, and only the store
    /// may place it.
    func logWorkout(trackerID: String, distance: Double?, distanceUnit: String?, moving: String?, elevation: Double?,
                    elevationUnit: String?, day: Date) async throws -> LoggedRow
    /// A form's row from one line, "reps=10, weight=60 kg"
    /// (`IntentLogging.resolveRow`). Only the app's own, as a workout is.
    func logRow(trackerID: String, values: String, note: String?, day: Date) async throws -> LoggedRow
    /// The day as it was; nil when that changed nothing: said twice, it is
    /// still done.
    @discardableResult func setDone(trackerID: String, done: Bool, day: Date) async throws -> DayBefore?
    /// Undoes a `setDone`, unless the day has been answered otherwise since.
    func putBack(_ before: DayBefore) async throws
    func clearDay(trackerID: String, day: Date) async throws
    /// Which timer Start means when none is named (`Clocks.armedClockTracker`):
    /// the one running, else the one started last, else the only one. nil when
    /// the person has to choose, or has none.
    func usualTimer() async throws -> TrackerSnapshot?
    /// `category` is one of the tracker's own, however it was said; any other is
    /// refused (`IntentLogging.pick`).
    func startClock(trackerID: String, category: String?) async throws -> ClockChange
    /// nil when none ran.
    func stopClock() async throws -> SessionSnapshot?
    func runningClock() async throws -> RunningClockSnapshot?
    func addListEntry(trackerID: String, text: String, title: String?, choice: String?) async throws

    func todayProgress(now: Date) async throws -> DayProgressSnapshot
    /// Of a tracker with a streak goal; none of anything else.
    func streak(trackerID: String, now: Date) async throws -> StreakReading

    /// The ones the account made or joined.
    func challenges() async throws -> [ChallengeSnapshot]
    func challengeStanding(id: String, now: Date) async throws -> ChallengeStandingSnapshot?
    /// A challenge's link to join by, or with none the account's own invite;
    /// nil where the app has nothing to share.
    func inviteLink(challengeID: String?) async throws -> URL?
    /// How many of your notifications are new; nil while nothing has said.
    func newNotifications() async throws -> Int?
    /// The whole account, as Your data's file has it. It waits for the private
    /// values to be read, and says which it goes without where they can't be.
    func exportAll(now: Date) async throws -> AccountExport
}

public extension TrackerIntentService {
    /// Stops the clock that began then, and no other: what asks may have been
    /// drawn before that one was stopped and another started, on another device
    /// too. nil when it isn't the one running.
    @discardableResult func stopClock(begunAt start: Date) async throws -> SessionSnapshot? {
        // A date may lose its fraction on its way through the system.
        guard let running = try await runningClock(), abs(running.startedAt.timeIntervalSince(start)) < 1 else { return nil }
        return try await stopClock()
    }
}
