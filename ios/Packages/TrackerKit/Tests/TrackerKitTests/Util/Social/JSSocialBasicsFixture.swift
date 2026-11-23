import Foundation
import Testing
import TrackerKit

/// Reads the `js-social-basics-*.json` fixtures: cases and what the web's
/// own moderation.js, notifications.js and profile.js answered for them,
/// written by `ios/Tools/trackerkit-data/social-basics.mjs`
/// (Fixtures/README.md). Not a suite; `ModerationTests`,
/// `NotificationsTests` and `EffectiveProfileTests` run every row, with
/// `Mismatches`.
enum JSSocialBasicsFixture {
    /// The folder a larger run of the same exporter was written to, when the
    /// environment names one (`social-basics.mjs#build`). The committed
    /// files are a few hundred rows a function; this is how thousands are
    /// compared without committing them.
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_SOCIAL_BASICS_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    static func load<T: Decodable>(_ name: String, as type: T.Type = T.self) throws -> T {
        guard let override else { return try JSCoreFixture.load(name) }
        let url = URL(fileURLWithPath: override).appendingPathComponent("\(name).json")
        return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }
}

/// `js-social-basics-moderation.json` (ModerationTests).
struct JSModerationFixture: Decodable {
    var types: [String]
    var failureWords: [String: String]
    var block: [Block]
    var person: [Person]
    var snippet: [Snippet]
    var target: [Target]
    var failure: [Failure]

    struct Block: Decodable { var following: Bool?; var words: String }

    struct Person: Decodable {
        var p: Fields?
        var who: String
        var person: String
        var owner: String

        struct Fields: Decodable { var handle: String?; var name: String? }
    }

    /// `lone` says the JS text held half a surrogate pair, which `r` leaves out.
    struct Snippet: Decodable { var text: String?; var max: Int?; var r: String; var lone: Bool? }

    struct Target: Decodable {
        var t: Fields?
        var viewer: String?
        var can: Bool
        var subject: ReportSubject?
        var title: String
        var detail: String
        var key: String
        var lone: Bool?

        /// A target as the JS was handed it: any key may be missing, `type` too.
        struct Fields: Decodable {
            var type: String?
            var did: String?
            var uri: String?
            var collection: String?
            var handle: String?
            var name: String?
            var label: String?
            var trackerName: String?
            var noun: String?

            var target: ReportTarget {
                ReportTarget(type: type ?? "", did: did, uri: uri, collection: collection, handle: handle, name: name,
                             label: label, trackerName: trackerName, noun: noun)
            }
        }
    }

    struct Failure: Decodable { var status: Int?; var code: String?; var online: Bool?; var r: String }
}

/// `js-social-basics-notifications.json`, and the `-gb` file, which holds
/// `groups` alone (NotificationsTests).
struct JSNotificationsFixture: Decodable {
    /// The locale the older days' words are in, as `en_US`.
    var locale: String
    var typeWord: [String: String]?
    var rows: [Row]?
    var groups: [Group]

    struct Row: Decodable {
        var n: NotificationRow?
        /// Milliseconds since 1970; nil where the JS answered NaN.
        var t: Double?
        var text: String
        var target: Target?
        var clock: String

        struct Target: Decodable {
            var kind: String
            var did: String?
            var handle: String?
            var uri: String?
        }
    }

    struct Group: Decodable {
        var now: Int
        var items: [NotificationRow]
        var days: [Day]

        struct Day: Decodable {
            var key: String
            var label: String
            var today: Bool
            var count: Int
            var countText: String
            var rows: [Line]

            /// `i` is the row's place in `items`.
            struct Line: Decodable { var i: Int; var at: Int? }
        }
    }
}

/// `js-social-basics-profile.json` (EffectiveProfileTests).
struct JSProfileFixture: Decodable {
    var limits: Limits
    var rows: [Row]

    struct Limits: Decodable { var displayNameMax: Int; var bioMax: Int }

    struct Row: Decodable {
        var value: JSONValue?
        var session: Session?
        var r: Answer
        /// The record holds a field of the wrong kind: `r` is the JS's answer
        /// for the record as a lens reads it.
        var coerced: Bool?

        struct Session: Decodable {
            var handle: String?
            var displayName: String?
            var avatar: String?
            var description: String?
        }

        struct Answer: Decodable {
            var hasCustom: Bool
            var handle: String
            var displayName: String
            var description: String
            var avatarBlob: JSONValue?
            var bannerBlob: JSONValue?
            var bskyAvatarUrl: String?
        }
    }
}
