// The one collection registry (docs/ios/port/01-model.md §3.1, §4.8;
// 00-conventions.md §3.16): `TRACKER_COLLECTIONS` of
// src/services/trackerService.js, in its key order (26 since D-47). `checkins`
// (the setup singleton) and `checkin` (one occurrence) differ by one letter:
// always go through the cases.

import Foundation

/// The lexicon namespace: the one place to rename.
public let trackerNS = "app.ethogram"

/// The rkey of every singleton record.
public let singletonRkey = "self"

public enum TrackerCollection: String, CaseIterable, Sendable, Codable {
    case number, time, list, dataset, game, project, entry
    /// A form row's private part: personal space only.
    case entryPart
    case folder
    /// An area's private part: personal space only.
    case folderPart
    case challenge, challengeParticipant
    case comment, follow, like, block, dashboard
    case dashboardWidget = "dashboard.widget"
    case preferences, progress, referral, profile, timer
    /// The check-in setup singleton (rkey "self").
    case checkins
    /// One check-in occurrence.
    case checkin
    /// The settings and check-in times the web keeps in the personal space
    /// (D-47): this app neither reads nor writes them yet.
    case privateSettings

    /// The full NSID, `app.ethogram.<name>`.
    public var nsid: String { "\(trackerNS).\(rawValue)" }

    /// The case for a full NSID (compared by code units, as the JS compares
    /// strings); nil for another namespace or an unknown name.
    public init?(nsid: String) {
        let prefix = Array("\(trackerNS).".utf8)
        let bytes = Array(nsid.utf8)
        guard bytes.count > prefix.count, bytes.starts(with: prefix) else { return nil }
        let rest = String(decoding: bytes[prefix.count...], as: UTF8.self)
        guard let match = TrackerCollection.allCases.first(where: { $0.rawValue.utf8.elementsEqual(rest.utf8) })
        else { return nil }
        self = match
    }

    /// The records kept under rkey "self".
    public var isSingleton: Bool {
        switch self {
        case .preferences, .progress, .referral, .profile, .timer, .checkins, .privateSettings: true
        default: false
        }
    }

    /// Written only into the personal space, never to the public repo; never
    /// a `repo:` OAuth scope (backend/lib/scopes.js `SPACE_ONLY_COLLECTIONS`).
    /// Parts are keyed by their record's rkey, not "self".
    public var isSpaceOnly: Bool { self == .entryPart || self == .folderPart || self == .privateSettings }

    /// The substrate of the six tracker collections; nil for the rest.
    public var substrate: Substrate? { Substrate(rawValue: rawValue) }

    /// backend/lib/scopes.js `APP_COLLECTIONS`: every record NSID but the
    /// space-only ones, sorted (one `repo:` scope each).
    public static var appCollections: [String] {
        allCases.filter { !$0.isSpaceOnly }.map(\.nsid).sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
    }
}

public extension Substrate {
    /// `TRACKER_SUBSTRATES` / `SUBSTRATE_ORDER`.
    static let order: [Substrate] = allCases

    /// The substrate's own collection.
    var collection: TrackerCollection {
        switch self {
        case .number: .number
        case .time: .time
        case .list: .list
        case .dataset: .dataset
        case .game: .game
        case .project: .project
        }
    }

    /// The substrate whose collection is `nsid`; nil for any other NSID.
    init?(collection nsid: String) {
        guard let s = TrackerCollection(nsid: nsid)?.substrate else { return nil }
        self = s
    }

    /// The lexicon `default` of `inputMethod`: number and list require one,
    /// project has none.
    var lexiconDefaultInputMethod: InputMethod? {
        switch self {
        case .time: .clock
        case .dataset: .form
        case .game: .scorecard
        default: nil
        }
    }
}
