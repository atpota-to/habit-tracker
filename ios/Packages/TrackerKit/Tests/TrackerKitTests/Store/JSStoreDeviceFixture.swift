import Foundation
import Synchronization
import Testing
import TrackerKit

/// Reads the `js-store-device-*.json` fixtures: trackerStore.js's check-in
/// setup normalisers, state/checkinDevice.js step by step and
/// state/uiStore.js step by step, run as the web runs them, written by
/// `ios/Tools/trackerkit-data/store-device.mjs` (Fixtures/README.md). Not a
/// suite; `CheckinSetupNormalizeTests`, `CheckinDeviceStoreTests` and
/// `ComposeRequestsTests` run every row.
enum JSStoreDeviceFixture {
    /// The folder a larger run of the same exporter was written to, when
    /// the environment names one (`store-device.mjs#build`).
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_STORE_DEVICE_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    static func load<T: Decodable>(_ name: String, as type: T.Type = T.self) throws -> T {
        guard let override else { return try JSCoreFixture.load(name) }
        let url = URL(fileURLWithPath: override).appendingPathComponent("\(name).json")
        return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }

    /// An ISO instant of the fixtures as a `Date`.
    static func date(_ iso: String) throws -> Date {
        try #require(JSDate.parse(iso, cal: JSCoreFixture.london))
    }

    /// A JSON text as a value, so two texts are compared by what they say
    /// and not by the order of their keys. Nil for a text that is not JSON.
    static func json(_ text: String?) -> JSONValue? {
        text.flatMap { try? TrackerJSON.decode(Data($0.utf8)) }
    }

    /// Whether two stored texts say the same: the same JSON, or the same
    /// text where either is not JSON.
    static func sameText(_ a: String?, _ b: String?) -> Bool {
        guard let a, let b else { return a == nil && b == nil }
        if let x = json(a), let y = json(b) { return x == y }
        return a == b
    }

    /// The ids `newCheckinId` falls back to: the fixture's one TID.
    struct StubIDs: IDSource {
        var tidValue: String

        func tid() -> String {
            tidValue
        }

        func opId() -> String {
            "op"
        }
    }

    /// A clock a test moves: the device store reads it at each prune.
    final class MovableClock: StoreClock {
        private let moment: Mutex<Date>
        let cal: JSCalendar
        let locale = Locale(identifier: "en_US")

        init(now: Date, zone: String) throws {
            moment = Mutex(now)
            cal = JSCalendar(timeZone: try #require(TimeZone(identifier: zone)))
        }

        func now() -> Date {
            moment.withLock { $0 }
        }

        func set(_ date: Date) {
            moment.withLock { $0 = date }
        }
    }

    // MARK: js-store-device-setup

    struct Setup: Decodable {
        var now: String
        var tid: String
        var refusedWords: String
        var clampText: [ClampText]
        var cleanPauses: [CleanPauses]
        var endPausesAt: [EndPausesAt]
        var normalizeSchedule: [NormalizeSchedule]
        var normalizeCheckin: [NormalizeCheckin]
        var cleanCheckinTrackers: [Trackers]
        var refuseSpaceTrackers: [Refuse]
        var newCheckinId: NewCheckinId
        var reorderCheckins: [ReorderCheckins]
        var reorderTrackers: [ReorderTrackers]

        struct ClampText: Decodable {
            var value: JSONValue?
            var max: Int
            var result: String
        }

        struct CleanPauses: Decodable {
            var list: JSONValue?
            var result: [JSONObject]
        }

        struct EndPausesAt: Decodable {
            var pauses: [JSONObject]
            var at: String
            var result: [JSONObject]
        }

        struct NormalizeSchedule: Decodable {
            var schedule: JSONValue?
            var result: JSONObject
        }

        struct NormalizeCheckin: Decodable {
            var checkin: JSONValue?
            var now: String
            var result: JSONObject?
        }

        struct Trackers: Decodable {
            var list: JSONValue?
            var result: [String]
        }

        struct Refuse: Decodable {
            var list: JSONValue?
            var result: Bool
        }

        struct NewCheckinId: Decodable {
            var states: [State]
            var rows: [Row]

            /// The ids of the setup's check-ins and the `checkin` of each
            /// occurrence record, either of which may be no string.
            struct State: Decodable {
                var checkins: [JSONValue]
                var occurrences: [JSONValue]
            }

            struct Row: Decodable {
                var state: Int
                var wanted: String?
                var result: String
            }
        }

        struct ReorderCheckins: Decodable {
            var items: [JSONObject]
            var keys: [String]?
            var result: [JSONObject]
        }

        struct ReorderTrackers: Decodable {
            var items: [String]
            var keys: [String]?
            var result: [String]
        }
    }

    // MARK: js-store-device-settings

    struct Settings: Decodable {
        var zone: String
        var sequences: [Sequence]

        struct Sequence: Decodable {
            var name: String
            var now: String
            var stored: [String: String]
            var steps: [Step]
        }

        /// What the step did (`do` and its arguments), its answer, and the
        /// store and its storage after it.
        struct Step: Decodable {
            var `do`: String
            var did: String?
            var id: String?
            var fields: JSONObject?
            var date: String?
            var uri: String?
            var key: String?
            var on: Bool?
            var now: String?
            var result: Bool?
            var forgot: [String]?
            var snapshot: Snapshot
            var settings: [String: Device]
            var stored: [String: String]
        }

        /// `getCheckinDevice()`.
        struct Snapshot: Decodable {
            var did: String?
            var checkins: [String: JSONObject]
            var later: [String: [String]]
            var letGo: [String]
            var keyboardShortcuts: Bool
        }

        /// `deviceSettingsFor(id)`.
        struct Device: Decodable {
            var times: [String]
            var window: Window?
            var remind: Bool
        }

        struct Window: Decodable {
            var from: String
            var to: String
        }
    }

    // MARK: js-store-device-compose

    struct Compose: Decodable {
        var maxQueued: Int
        var sequences: [Sequence]

        struct Sequence: Decodable {
            var name: String
            var steps: [Step]
        }

        struct Step: Decodable {
            var `do`: String
            var n: Int?
            var kind: String?
            var got: [Int?]
            var pending: Int
        }
    }
}
