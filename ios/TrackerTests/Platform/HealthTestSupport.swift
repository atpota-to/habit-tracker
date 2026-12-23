// Trackers, links, entries and samples for Apple Health's tests, and the
// engine over a store in memory.

import Foundation
import HealthKit
import Synchronization
import TrackerKit

@testable import Tracker

/// The engine, on a phone in London on 18 October 2026 at 20:20.
nonisolated final class HealthBench: Sendable {
    static let did = "did:plc:me"
    let cal: JSCalendar
    let kit: FakeHealthKit
    let file: FakeHealthFile
    let sync: HealthSync
    private let time: Mutex<Date>
    private let allowed = Mutex(true)

    init(_ zone: String = "Europe/London", now: String = "2026-10-18T19:20:00.000Z", _ earlier: HealthBench? = nil) {
        let cal = JSCalendar(timeZone: TimeZone(identifier: zone)!)
        self.cal = cal
        kit = earlier?.kit ?? FakeHealthKit(cal)
        file = earlier?.file ?? FakeHealthFile()
        time = Mutex(Self.at(now))
        let boxed = Held()
        sync = HealthSync(kit: kit, saved: file, now: { boxed.bench?.now ?? .now }, calendar: { cal }, maySave: { _ in boxed.bench?.allowed.withLock { $0 } ?? false })
        boxed.set(self)
    }

    private final class Held: Sendable {
        private let box = Mutex<HealthBench?>(nil)
        var bench: HealthBench? { box.withLock { $0 } }
        func set(_ bench: HealthBench) { box.withLock { $0 = bench } }
    }

    var now: Date { time.withLock { $0 } }
    func setNow(_ iso: String) { time.withLock { $0 = Self.at(iso) } }
    func setAllowed(_ isAllowed: Bool) { allowed.withLock { $0 = isAllowed } }

    static func at(_ iso: String) -> Date { JSDate.parse(iso, cal: JSCalendar(timeZone: .gmt))! }
    /// A local wall time.
    func at(_ day: String, _ hour: Int = 0, _ minute: Int = 0) -> Date { cal.parseLocal(day: day, hour: hour, minute: minute)! }

    // MARK: Records

    static func tracker(_ rkey: String, _ value: JSONObject = [:], _ kind: Substrate = .number, space: String? = nil) -> TrackerRef {
        var record: JSONObject = ["name": .string(rkey), "inputMethod": "value"]
        record.merge(value) { _, given in given }
        return TrackerRef(uri: "at://\(did)/\(kind.collection.nsid)/\(rkey)", rkey: rkey, collection: kind.collection.nsid, space: space, value: record)
    }

    static func link(_ metric: String, _ direction: HealthLinkDirection = .read, _ more: JSONObject = [:]) -> HealthLink {
        HealthLink(raw: ["metric": .string(metric), "direction": .string(direction.rawValue)].merging(more) { _, given in given })
    }

    static func entry(_ rkey: String, of tracker: TrackerRef, _ value: JSONObject) -> EntryRef {
        EntryRef(uri: "at://\(did)/to.atpota.tracker.entry/\(rkey)", rkey: rkey, collection: "to.atpota.tracker.entry", space: tracker.spaceURI,
                 value: ["tracker": .string(tracker.uri)].merging(value) { _, given in given })
    }

    static func day(_ day: String, _ value: Int, of tracker: TrackerRef, logged: String = "2026-10-18T10:00:00.000Z") -> EntryRef {
        entry(deterministicEntryRkey(trackerUri: tracker.uri, date: day), of: tracker, ["date": .string(day), "value": .int(value), "createdAt": .string(logged)])
    }

    // MARK: Samples of other apps

    func quantity(_ id: HKQuantityTypeIdentifier, _ value: Double, _ unit: HKUnit, _ start: Date, for seconds: TimeInterval = 0) -> HKSample {
        HKQuantitySample(type: HKQuantityType(id), quantity: HKQuantity(unit: unit, doubleValue: value), start: start, end: start + seconds)
    }

    func category(_ id: HKCategoryTypeIdentifier, _ value: Int = 0, _ start: Date, for seconds: TimeInterval = 0) -> HKSample {
        HKCategorySample(type: HKCategoryType(id), value: value, start: start, end: start + seconds,
                         // HealthKit makes none without it.
                         metadata: id == .menstrualFlow ? [HKMetadataKeyMenstrualCycleStart: false] : nil)
    }

    func water(_ ml: Double, _ start: Date) -> HKSample { quantity(.dietaryWater, ml, .literUnit(with: .milli), start) }

    // MARK: What it says

    /// "2026-10-18 = 250".
    func values(_ link: HealthLink, of tracker: TrackerRef, _ days: String...) async throws -> [String] {
        try await sync.dailyValues(link, of: tracker, days: days, cal: cal).map { "\($0.day) = \(Self.short($0.value))" }
    }

    static func short(_ value: Double) -> String { jsString(.double((value * 1e6).rounded() / 1e6)) }

    /// What this app saved: "DietaryWater 250 mL 2026-10-18 11:00".
    var saved: [String] {
        kit.ours.map { sample in
            let at = cal.parts(of: sample.startDate), type = sample.sampleType.identifier.replacing(/HK(Quantity|Category)TypeIdentifier/, with: "")
            let value = (sample as? HKQuantitySample).map { " \($0.quantity)" } ?? ""
            let long = sample.endDate.timeIntervalSince(sample.startDate)
            return "\(type)\(value) \(cal.dayKey(sample.startDate)) \(at.hour):\(at.minute < 10 ? "0" : "")\(at.minute)" + (long > 0 ? " for \(Int(long))" : "")
        }
    }
}

nonisolated let measuredWater: JSONObject = ["dimension": "volume", "unit": "ml", "scale": 1]
nonisolated let measuredWeight: JSONObject = ["dimension": "mass", "unit": "g", "scale": 1]
