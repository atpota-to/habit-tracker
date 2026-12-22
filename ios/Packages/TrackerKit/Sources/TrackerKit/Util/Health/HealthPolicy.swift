// Which Apple Health types may leave the device, and the presets a person
// picks from (docs/ios/port/25-health-opt-in.md §2.3, §2.5, §9.4).
//
// THE ALLOW-LIST. `HealthPolicy.everydayMetrics` is the only list: any other
// id, one added later included, is sensitive. A sensitive type is read and
// shown on this device, never copied into a record, never saved to Apple
// Health, and its link stays in the device file, since a public record naming
// the type would say what the person tracks.
//
// The presets are 20 §9's rows (`HealthMapping`) in the picker's order, with
// the group each is under. Their words are `HealthWords`.

import Foundation

public enum HealthTier: String, Sendable, Hashable, Codable { case everyday, sensitive }

/// What this build allows, passed in so a test can turn copying off.
public struct HealthFlags: Sendable, Hashable {
    /// `FeatureFlags.healthCopying`: may figures be copied into records at all?
    public var copying: Bool
    /// A consent given under older words than these holds copying.
    public var minimumWordsVersion: Int

    public init(copying: Bool, minimumWordsVersion: Int) {
        self.copying = copying
        self.minimumWordsVersion = minimumWordsVersion
    }

    public static let shipping = HealthFlags(copying: FeatureFlags.healthCopying,
                                             minimumWordsVersion: HealthWords.consentVersion)
}

/// The picker's headings (§2.5), in order.
public enum HealthPresetGroup: String, Sendable, Hashable, CaseIterable {
    case activity, body, sleepAndMindfulness, workouts, foodAndDrink, selfCare, keptHere
}

/// One card of "What it reads" (§2.5).
public struct HealthPreset: Sendable, Hashable, Identifiable {
    public let id: String
    /// A `HealthMetric` id, or whatever a link this build doesn't know stores.
    public let metric: String
    public let group: HealthPresetGroup
    /// Each sample is an entry of its own (a workout, a mindful session)
    /// rather than part of a day's figure.
    public let isEvent: Bool
    /// A workout tracker's sport (`Workout.sports`' id); nil for the rest.
    public let sport: String?

    public init(id: String, metric: String, group: HealthPresetGroup, isEvent: Bool, sport: String? = nil) {
        self.id = id
        self.metric = metric
        self.group = group
        self.isEvent = isEvent
        self.sport = sport
    }

    /// 20 §9's row: the tracker it makes and how it fills in.
    public var mapping: HealthMapping? { HealthMapping.mapping(id) }

    /// Never copied, never saved, its link kept on this device.
    public var isSensitive: Bool { HealthPolicy.tier(of: metric) == .sensitive }

    /// May what the person logs be saved to Apple Health as this? The type
    /// allows it and so does the preset: `workedOut` and the workout trackers
    /// only read.
    public var canSave: Bool {
        sport == nil && HealthPolicy.maySave(metric) && mapping?.direction != .read
    }
}

public enum HealthPolicy {
    /// §2.3, exactly: every id not here is sensitive.
    public static let everydayMetrics: Set<String> = [
        "steps", "walkingRunningDistance", "activeEnergy", "exerciseMinutes", "standHours", "flightsClimbed",
        "bodyMass", "bodyFat", "sleep", "mindfulSession", "workout", "water", "caffeine", "toothbrushing",
    ]

    public static func tier(of metric: String) -> HealthTier {
        everydayMetrics.contains(metric) ? .everyday : .sensitive
    }

    /// May its figures be copied into a record, with the person's consent?
    public static func mayCopy(_ metric: String, flags: HealthFlags) -> Bool {
        flags.copying && tier(of: metric) == .everyday
    }

    /// May the app save it to Apple Health, with the person's consent?
    public static func maySave(_ metric: String) -> Bool {
        tier(of: metric) == .everyday && HealthMetric(rawValue: metric)?.isWritable == true
    }

    /// Does the link go in the tracker's record (`health`), or stay in this
    /// device's file?
    public static func linkLivesInRecord(_ metric: String) -> Bool {
        tier(of: metric) == .everyday
    }
}

public enum HealthPresets {
    /// §2.5's presets, in the picker's order.
    public static let all: [HealthPreset] = HealthMapping.all.map { m in
        HealthPreset(id: m.id, metric: m.metric.rawValue, group: group(of: m),
                     isEvent: m.sport != nil || m.substrate == .time, sport: m.sport?.rawValue)
    }

    private static func group(of m: HealthMapping) -> HealthPresetGroup {
        switch m.metric {
        case .steps, .walkingRunningDistance, .activeEnergy, .exerciseMinutes, .standHours, .flightsClimbed: .activity
        case .bodyMass, .bodyFat: .body
        case .sleep, .mindfulSession: .sleepAndMindfulness
        case .workout: .workouts
        case .water, .caffeine: .foodAndDrink
        case .toothbrushing: .selfCare
        case .restingHeartRate, .hrvSDNN, .hrvRMSSD, .bloodPressure, .alcoholicDrinks, .stateOfMind, .menstrualFlow,
             .menopausalState: .keptHere
        }
    }

    private static let byId = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    public static func preset(_ id: String) -> HealthPreset? {
        byId[id]
    }

    /// The preset a first-run idea can fill in from (§3.1, by its key in
    /// `FirstRunIdeas`), or nil.
    public static func firstRun(ideaKey: String) -> HealthPreset? {
        switch ideaKey {
        case "steps", "sleep", "weight": preset(ideaKey)
        case "meditation": preset("meditated")
        default: nil
        }
    }

    /// The presets this tracker, as it is, could use (§4.2, §5.1), in the
    /// picker's order. None for a tracker with a connection, read before
    /// anything else about it: a record never holds both. A workout tracker
    /// has its own sport's only.
    public static func candidates(for tracker: TrackerRef) -> [HealthPreset] {
        guard !Connections.hasConnection(tracker) else { return [] }
        return all.filter { $0.mapping?.fits(tracker) == true }
    }

    /// What a tracker with no link is offered (§5.1, §5.2), as it is.
    /// `readerName`: the other workout tracker that reads its sport on this
    /// device, if any.
    public static func offer(for tracker: TrackerRef, readerName: String? = nil) -> HealthOffer {
        let able = candidates(for: tracker)
        if let readerName, able.contains(where: { $0.sport != nil }) { return .otherReader(name: readerName) }
        if !able.isEmpty { return .link(able.map(\.id)) }
        guard !Connections.hasConnection(tracker), let drink = drinkInVessels(tracker) else { return .noOffer }
        return .newTrackerOnly(preset: drink.preset, unit: drink.unit)
    }

    /// Water in glasses or coffee in cups: a tracker of what Apple Health
    /// counts, in a unit that says no amount. Told by its name, since a glass
    /// may be of wine.
    private static func drinkInVessels(_ t: TrackerRef) -> (preset: String, unit: String)? {
        guard t.substrate == .number, t.tracker.dimensionRaw == nil else { return nil }
        let unit = JSText.trim(t.tracker.unit ?? "")
        let words = Set(t.tracker.name.lowercased().split { !$0.isLetter }.map(String.init))
        let vessels: Set = ["glass", "glasses", "bottle", "bottles", "cup", "cups", "mug", "mugs", "shot", "shots"]
        guard vessels.contains(unit.lowercased()) else { return nil }
        if !words.isDisjoint(with: ["water", "hydration"]) { return ("water", unit) }
        if !words.isDisjoint(with: ["caffeine", "coffee", "coffees", "espresso", "tea"]) { return ("caffeine", unit) }
        return nil
    }

    /// The preset with this id, or one that stands for an id this build
    /// doesn't know: a workout tracker's, of a sport it doesn't, or a type
    /// held on this device.
    static func known(_ id: String) -> HealthPreset {
        if let preset = preset(id) { return preset }
        let workout = "workout-"
        guard id.utf8.starts(with: workout.utf8) else {
            return HealthPreset(id: id, metric: id, group: .keptHere, isEvent: false)
        }
        return HealthPreset(id: id, metric: HealthMetric.workout.rawValue, group: .workouts, isEvent: true,
                            sport: String(decoding: id.utf8.dropFirst(workout.utf8.count), as: UTF8.self))
    }

    /// The preset a stored link is, from its metric and the tracker it is on:
    /// mindful minutes fill in a time tracker, a yes or no, or an amount, and
    /// a workout a workout tracker, a time tracker or a yes or no. A metric
    /// this build has no preset for (or doesn't know) gives one with the
    /// metric's own id, which `HealthPolicy` holds on this device, and a sport
    /// it doesn't know one `preset(_:)` has no row for.
    public static func preset(of link: HealthLink, trackerURI: String, sport: String?) -> HealthPreset {
        let metric = link.metric ?? ""
        if metric == HealthMetric.workout.rawValue, let sport { return known("workout-\(sport)") }
        let collection = SpaceURI.parse(trackerURI)?.collection ?? collectionOfPublicUri(trackerURI)
        let timed = collection.flatMap(Substrate.init(collection:)) == .time
        let id: String? = switch HealthMetric(rawValue: metric) {
        case .mindfulSession: timed ? "mindfulSessions" : link.aggregation == .any ? "meditated" : "mindfulMinutes"
        case .workout: timed ? "workouts" : "workedOut"
        default: all.first { $0.metric == metric }?.id
        }
        return known(id ?? metric)
    }
}
