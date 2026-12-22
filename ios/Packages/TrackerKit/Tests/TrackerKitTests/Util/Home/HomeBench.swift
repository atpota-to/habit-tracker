// What Home's suites share (docs/ios/port/05-utils-trackers.md §5.8): the
// preview account `scripts/check-home.mjs` reads (`Fixtures/preview-london-…`),
// one variant built at one moment and read at another, and Home's calls over
// it. London, en-US, on metric unless said. A helper, not a suite.

import Foundation
import Testing
@testable import TrackerKit

struct HomeBench {
    typealias H = HomeModel

    static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let en = Locale(identifier: "en_US")
    static let gb = Locale(identifier: "en_GB")
    /// check-home's `PREVIEW_DID`.
    static let did = "did:plc:preview7harness7fixturez"
    static let metric = UnitsViewer(system: .metric, did: did)
    static let imperial = UnitsViewer(system: .imperial, did: did)

    var trackers: [TrackerRef]
    var health: [String: HealthDeviceEntry] = [:]
    var entriesByTracker: [String: [EntryRef]]
    var config: CheckinsValue?
    var records: [OccurrenceRecord]
    var devices: [String: CheckinDevice]
    var later: [String: [String]]
    var letGo: Set<String> = []
    var remindersLive = true
    var now: Date
    var viewer = metric

    /// check-home's `stateOf(variant, built, now)`: `built` as "2020", `now`
    /// as "2026-10-19T07:30", both London's.
    init(_ variant: String = "artboard", built: String = "2020", at now: String = "2026-10-18T20:20") throws {
        let file = try TrackerJSON.decode(Fixtures.data("preview-london-2026-10-18T\(built).json"))
        let v = try #require(file.objectValue?["variants"]?.objectValue?[variant]?.objectValue, "no variant \(variant)")
        let snapshot = try #require(v["snapshot"]?.objectValue), device = try #require(v["device"]?.objectValue)
        func records(_ list: JSONValue?, _ collection: String) throws -> [RepoRecord] {
            try (list?.arrayValue ?? []).map { try RepoRecord(persisted: $0.objectValue ?? [:], defaultCollection: collection, did: Self.did) }
        }
        trackers = try records(snapshot["trackers"], "to.atpota.tracker.number")
        entriesByTracker = try (snapshot["entriesByTracker"]?.objectValue ?? [:]).mapValues { try records($0, "to.atpota.tracker.entry") }
        config = (snapshot["checkins"]?.objectValue?["value"]?.objectValue).map(CheckinsValue.init(raw:))
        self.records = try records(snapshot["checkinRecords"], "to.atpota.tracker.checkin").map(OccurrenceRecord.init)
        devices = try (device["settings"]?.objectValue ?? [:]).mapValues {
            try JSONDecoder().decode(CheckinDevice.self, from: JSONEncoder().encode($0))
        }
        later = (device["later"]?.objectValue ?? [:]).mapValues { ($0.arrayValue ?? []).compactMap(\.stringValue) }
        self.now = Self.at(now)
    }

    /// A London wall-clock time, "2026-10-18T20:20".
    static func at(_ text: String) -> Date { JSDate.parse(text, cal: cal)! }

    func t(_ name: String) throws -> TrackerRef {
        try #require(trackers.first { $0.value["name"] == .string(name) }, "no tracker named \(name)")
    }
    func e(_ name: String) throws -> [EntryRef] { try entriesByTracker[t(name).uri] ?? [] }
    var context: ProjectContext { ProjectContext(trackers: trackers, entriesByTracker: entriesByTracker) }
    var laterFor: @Sendable (String, String) -> [String] { { [later] in later["\($0)|\($1)"] ?? [] } }

    /// The same with only the check-ins named.
    func only(_ ids: String...) -> HomeBench {
        with { raw in
            raw["checkins"] = .array((raw["checkins"]?.arrayValue ?? []).filter { c in ids.contains { c.objectValue?["id"] == .string($0) } })
        }
    }
    func with(_ patch: (inout JSONObject) -> Void) -> HomeBench {
        var out = self, raw = config?.raw ?? [:]
        patch(&raw)
        out.config = CheckinsValue(raw: raw)
        return out
    }
    func change(_ patch: (inout HomeBench) -> Void) -> HomeBench {
        var out = self
        patch(&out)
        return out
    }

    // MARK: Home's calls

    func checkins() -> HomeCheckins {
        H.homeCheckins(config, devices: .map(devices), records: records, trackers: trackers, health: health, entriesByTracker: entriesByTracker,
                       laterFor: laterFor, letGo: letGo, remindersLive: remindersLive, now: now, cal: Self.cal)
    }
    func soFar(_ pending: Set<String> = []) -> [SoFarRow] {
        H.soFarToday(trackers: trackers, entriesByTracker: entriesByTracker, config: config, pending: pending, now: now, cal: Self.cal,
                     locale: Self.en, viewer: viewer)
    }
    func today() -> TodaySplit {
        H.todayTrackers(trackers: trackers, entriesByTracker: entriesByTracker, config: config, now: now, cal: Self.cal,
                        device: { _ in nil })
    }
    func newWeek() -> [SoFarRow] {
        H.newWeekReadings(trackers: trackers, entriesByTracker: entriesByTracker, config: config, now: now, cal: Self.cal, locale: Self.en,
                          viewer: viewer)
    }
    func ledger(_ checkins: HomeCheckins? = nil) -> WeekLedger {
        let order = checkins.map { c in ([c.hero, c.upcoming] + c.others.map { $0 }).compactMap { $0?.id } }
        return H.weekLedger(trackers: trackers, entriesByTracker: entriesByTracker, config: config, order: order ?? [],
                            pending: checkins?.pending ?? [], pendingWord: checkins?.pendingWord ?? "tonight", now: now, cal: Self.cal,
                            locale: Self.en, viewer: viewer)
    }
    func subtitle(_ t: TrackerRef, _ entries: [EntryRef], offProfile: Bool = true, _ ctx: ProjectContext? = nil) -> String {
        H.trackerSubtitle(t, entries, now: now, ctx: ctx ?? context, offProfile: offProfile, device: nil, viewer: viewer, cal: Self.cal, locale: Self.en)
    }
    func subtitle(_ name: String) throws -> String { try subtitle(t(name), e(name)) }
    func words(_ t: TrackerRef, _ entries: [EntryRef], _ day: String, _ parts: PartsState? = nil) -> DayWords? {
        H.dayWords(t, entries, day, partsState: parts, locale: Self.en, viewer: viewer)
    }

    // MARK: A measured Run and Weight (D-24)

    /// check-home's `measuredState(st, patch)`: km at scale 1 as metres at 3,
    /// kg at scale 1 as grams at 1.
    func measured(_ patch: [String: JSONObject] = [:]) throws -> HomeBench {
        var out = self
        for (name, dimension, factor) in [("Run", "distance", 100_000), ("Weight", "mass", 1000)] {
            let i = try #require(out.trackers.firstIndex { $0.value["name"] == .string(name) })
            var value = out.trackers[i].value
            value.merge(try #require(Units.measureFields(dimension, picked: nil, system: .metric))) { $1 }
            if var goal = value["goal"]?.objectValue, let target = goal["targetValue"]?.intValue {
                goal["targetValue"] = .int(target * factor)
                value["goal"] = .object(goal)
            }
            value.merge(patch[name] ?? [:]) { $1 }
            out.trackers[i].value = value
            out.entriesByTracker[out.trackers[i].uri] = PageBench.scaled(out.entriesByTracker[out.trackers[i].uri] ?? [], by: factor)
        }
        return out
    }
}

extension WeekLedger {
    func row(_ name: String) throws -> LedgerRowModel {
        try #require(groups.flatMap(\.rows).first { $0.name == name }, "no row named \(name)")
    }
    /// `kind:text`, or the kind alone.
    func cells(_ name: String) throws -> [String] {
        try row(name).cells.map { c in c.text.flatMap { $0.isEmpty ? nil : "\(c.kind.rawValue):\($0)" } ?? c.kind.rawValue }
    }
}
