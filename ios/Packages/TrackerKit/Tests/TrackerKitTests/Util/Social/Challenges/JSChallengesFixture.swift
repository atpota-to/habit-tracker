import Foundation
import Testing
import TrackerKit

/// Reads the `js-challenges-*.json` fixtures: inputs and what the web's own
/// engagement.js, challenge.js, challengeView.js and groupsNotes.js answered
/// for them, written by `ios/Tools/trackerkit-data/challenges.mjs`
/// (Fixtures/README.md). Not a suite; `EngagementTests`, `ChallengeTests`,
/// `ChallengeReadingsTests` and `GroupsTests` run every row, with
/// `Mismatches`.
enum JSChallengesFixture {
    typealias F = JSAnalyticsFixture

    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London") ?? .gmt)
    static let newYork = JSCalendar(timeZone: TimeZone(identifier: "America/New_York") ?? .gmt)
    static let enUS = Locale(identifier: "en_US")
    static let enGB = Locale(identifier: "en_GB")

    /// The folder a larger run of the same exporter was written to, when the
    /// environment names one (`challenges.mjs#build`). The committed files
    /// are a few hundred rows a function; this is how thousands are
    /// compared without committing them.
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_CHALLENGES_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    /// The fixture `name`, as one JSON value: from the larger run's folder
    /// when it holds the file, else the committed one.
    static func load(_ name: String) throws -> JSONObject {
        var url = try #require(
            Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
            "\(name).json is not in the test bundle: run node ios/Tools/export-trackerkit-data.mjs")
        if let override {
            let other = URL(fileURLWithPath: override).appendingPathComponent("\(name).json")
            if FileManager.default.fileExists(atPath: other.path) { url = other }
        }
        return try F.object(try TrackerJSON.decode(Data(contentsOf: url)))
    }

    /// Says how many rows a suite compared, when the fixtures are a larger run.
    static func note(_ what: String, _ rows: Mismatches) {
        guard override != nil else { return }
        print("larger run: \(what): \(rows.checked) comparisons")
    }

    /// A record envelope as the exporter writes one (`{ substrate?, uri,
    /// rkey, space?, value }`), of the test account.
    static func record(_ value: JSONValue?, collection: String = TrackerCollection.number.nsid) throws -> RepoRecord {
        try RepoRecord(persisted: try F.object(value), defaultCollection: collection, did: "did:plc:alex")
    }

    /// A record envelope that may be `null`.
    static func optionalRecord(_ value: JSONValue?, collection: String = TrackerCollection.number.nsid) throws -> RepoRecord? {
        guard let value, !value.isNull else { return nil }
        return try record(value, collection: collection)
    }

    /// A challenge's value that may be `null` or left out.
    static func challengeValue(_ value: JSONValue?) -> ChallengeValue? {
        value?.objectValue.map(ChallengeValue.init(raw:))
    }

    /// A string that may be `null` or left out.
    static func text(_ value: JSONValue?) -> String? {
        value?.stringValue
    }

    /// A whole number that may be `null`.
    static func int(_ value: JSONValue?) -> Int? {
        value?.intValue
    }

    /// An instant, from whole milliseconds since 1970.
    static func instant(_ value: JSONValue?) throws -> Date {
        JSCoreFixture.date(ms: try F.int(value))
    }

    /// A status as the readings rows write one: `current` and `target` as
    /// `Number(x)` made them (a key left out is `undefined`, NaN; `null` is
    /// nil, which the port reads as JS `null`).
    static func status(_ value: JSONValue?) throws -> GoalStatus? {
        guard let o = value?.objectValue else { return nil }
        func figure(_ key: String) throws -> Double? {
            guard let x = o[key] else { return .nan }
            return try F.num(x)
        }
        return GoalStatus(type: o["type"]?.stringValue ?? "none", met: o["met"]?.boolValue, current: try figure("current"),
                          target: try figure("target"), unit: o["unit"]?.stringValue ?? "", direction: o["direction"]?.stringValue,
                          indeterminate: o["indeterminate"]?.boolValue ?? false)
    }

    /// A window as the readings rows write one.
    static func window(_ value: JSONValue?) -> ChallengeWindow? {
        guard let o = value?.objectValue else { return nil }
        return ChallengeWindow(totalDays: o["totalDays"]?.intValue, daysElapsed: o["daysElapsed"]?.intValue,
                               daysLeft: o["daysLeft"]?.intValue, startsInDays: o["startsInDays"]?.intValue)
    }

    /// A lifecycle by its name.
    static func lifecycle(_ value: JSONValue?) throws -> ChallengeLifecycle {
        try #require(ChallengeLifecycle(rawValue: try F.string(value)))
    }

    /// Words that hold a date, made the same on both sides in only the three
    /// things ICU versions write differently here, so every other character
    /// (the code's own commas and full stops among them) is compared exactly:
    /// the kind of space (04 §2.0.3: U+00A0, U+202F and U+2009 read as a
    /// space); September's short form, which later CLDR versions write `Sept`
    /// in en-GB (Node 22) where this platform's may write `Sep`; and the
    /// comma en-GB may put after a weekday before its day (`Monday, 4
    /// January`, 04 §2.0.3; the JS benches' `/^Wednesday,? 31 December/`).
    /// en-US's `Saturday, October 31` keeps its comma: a month follows it.
    static func dateWords(_ words: String) -> String {
        var spaced = String.UnicodeScalarView()
        for scalar in words.unicodeScalars {
            switch scalar.value {
            case 0xA0, 0x202F, 0x2009: spaced.append(" ")
            default: spaced.append(scalar)
            }
        }
        let tokens = String(spaced).split(separator: " ", omittingEmptySubsequences: false)
        var out = tokens.map { $0 == "Sept" ? "Sep" : String($0) }.joined(separator: " ")
        for day in ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"] {
            out = out.replacingOccurrences(of: "\\b\(day), (?=[0-9])", with: "\(day) ", options: .regularExpression)
        }
        return out
    }

    /// A JSON value as the text it is written as, keys sorted, so two values
    /// compare by code unit (Swift's `==` calls two spellings of one
    /// character the same string).
    static func written(_ value: JSONValue?) -> String {
        JSDraftsFixture.written(value)
    }
}
