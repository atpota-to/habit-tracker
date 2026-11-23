// The collection registry (01 §3.1, §4.8): trackerService.js's NS,
// TRACKER_COLLECTIONS and TRACKER_SUBSTRATES.
//
// Every NSID of this app is made here from `trackerNS`. Never write one as a
// literal anywhere else: renaming the namespace is an edit to that one line.

/// The lexicon namespace (`NS`).
public let trackerNS = "to.atpota.tracker"

/// The collections of the namespace, in `TRACKER_COLLECTIONS`' key order.
/// A case's raw value is what follows the namespace in its NSID.
///
/// `checkins` and `checkin` differ by one letter: the setup singleton and
/// one record per occurrence. Always go through these cases.
public enum TrackerCollection: String, CaseIterable, Sendable {
    case number, time, list, dataset, game, project, entry, folder, challenge, challengeParticipant
    case comment, follow, like, block, dashboard
    case dashboardWidget = "dashboard.widget"
    case preferences, progress, referral, profile, timer
    /// The check-in setup, a singleton.
    case checkins
    /// One check-in occurrence.
    case checkin

    /// `to.atpota.tracker.<raw value>`.
    public var nsid: String {
        "\(trackerNS).\(rawValue)"
    }

    /// The collection with this NSID, or nil when it is not one of this
    /// app's: another namespace, a collection since deleted
    /// (`to.atpota.tracker.habit`), or anything else.
    public init?(nsid: String) {
        // On bytes: `hasPrefix` goes by character, and an accent typed after
        // the dot would join it.
        let prefix = "\(trackerNS)."
        guard nsid.utf8.starts(with: prefix.utf8) else { return nil }
        self.init(rawValue: String(decoding: nsid.utf8.dropFirst(prefix.utf8.count), as: UTF8.self))
    }

    /// The six collections that hold one record at the key `self`.
    public var isSingleton: Bool {
        switch self {
        case .preferences, .progress, .referral, .profile, .timer, .checkins: true
        default: false
        }
    }

    /// The substrate whose trackers this collection holds, for the six
    /// tracker collections.
    public var substrate: Substrate? {
        Substrate(rawValue: rawValue)
    }
}

public extension Substrate {
    /// `TRACKER_SUBSTRATES` / `SUBSTRATE_ORDER`.
    static let order: [Substrate] = allCases

    /// The collection this substrate's trackers live in.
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

    /// The substrate of a tracker collection's NSID, or nil for any other
    /// string.
    init?(collection nsid: String) {
        guard let substrate = TrackerCollection(nsid: nsid)?.substrate else { return nil }
        self = substrate
    }

    /// The `inputMethod` this substrate's lexicon gives a tracker that
    /// names none: a time, dataset or game tracker has only the one. nil
    /// for number and list, whose lexicons require the key and give no
    /// default, and for a project, which has no input method.
    ///
    /// A reading only. Nothing writes it for a record that lacks the key.
    var lexiconDefaultInputMethod: InputMethod? {
        switch self {
        case .time: .clock
        case .dataset: .form
        case .game: .scorecard
        case .number, .list, .project: nil
        }
    }
}

/// The record key of every singleton.
public let singletonRkey = "self"
