// "You follow them on Bluesky" (docs/ios/port/06-utils-social.md §2.7, §3.5;
// `src/utils/friendsBluesky.js`): people you follow on Bluesky who use this
// app and whom you don't follow here yet, each with what they track. Someone
// with a public tracker uses the app; nobody is coloured or scored.

import Foundation

/// One person the card lists.
public struct BlueskySuggestion: Sendable, Hashable {
    public var did: String
    public var handle: String
    public var displayName: String
    public var avatar: String
    /// "Tracks climbing, sleep".
    public var line: String

    public init(did: String, handle: String, displayName: String, avatar: String, line: String) {
        self.did = did
        self.handle = handle
        self.displayName = displayName
        self.avatar = avatar
        self.line = line
    }
}

public enum FriendsBluesky {
    /// `SUGGEST_MAX`: how many people the card lists.
    public static let suggestMax = 3

    /// A tracker's name as it reads mid-sentence: "Sleep" is "sleep". A first
    /// word with a capital inside ("BJJ", "MyFitnessPal", "iPhone") keeps its
    /// case.
    public static func midSentence(_ name: String?) -> String {
        let name = JSText.trim(name ?? "")
        guard let first = name.unicodeScalars.first else { return "" }
        let word = JSText.collapseWS(name).split(separator: " ", maxSplits: 1).first.map(String.init) ?? ""
        let rest = String(String.UnicodeScalarView(word.unicodeScalars.dropFirst()))
        if !JSText.utf8Equal(rest, GoalText.jsLowerCase(rest)) { return name }
        // The JS lowers one UTF-16 unit: half of a pair has no lower case.
        guard first.value <= 0xFFFF else { return name }
        var lowered = String.UnicodeScalarView(GoalText.jsLowerCase(String(first)).unicodeScalars)
        lowered.append(contentsOf: name.unicodeScalars.dropFirst())
        return String(lowered)
    }

    /// "Tracks climbing, sleep" from their public trackers' names, in the order
    /// given, a name only once (case aside); "" with none. The first `max`: a
    /// line, not an inventory.
    public static func tracksLine(_ names: [String], max: Int = 2) -> String {
        var seen: Set<[UInt8]> = []
        var list: [String] = []
        for name in names {
            let word = midSentence(name)
            guard !word.isEmpty, seen.insert(Array(GoalText.jsLowerCase(word).utf8)).inserted else { continue }
            list.append(word)
        }
        return list.isEmpty ? "" : "Tracks \(list.prefix(Swift.max(0, max)).joined(separator: ", "))"
    }

    /// The people the card lists: the most public trackers first, then in your
    /// Bluesky follow order. Left out: you, anyone you follow here, either side
    /// of a block, and anyone with no public tracker. `trackersByDid` holds
    /// each person's tracker names.
    public static func blueskySuggestions(follows: [ActorSummary], trackersByDid: [String: [String]],
                                          viewerDid: String?, following: Set<String> = [], blocked: Set<String> = [],
                                          max: Int = 3) -> [BlueskySuggestion] {
        var seen: Set<String> = []
        var found: [(person: BlueskySuggestion, trackers: Int)] = []
        for person in follows {
            let did = person.did
            guard !did.isEmpty, !seen.contains(did), did != viewerDid, !following.contains(did),
                  !blocked.contains(did) else { continue }
            seen.insert(did)
            let trackers = trackersByDid[did] ?? []
            let line = tracksLine(trackers)
            if line.isEmpty { continue }
            found.append((BlueskySuggestion(did: did, handle: person.handle, displayName: person.displayName,
                                            avatar: person.avatar, line: line), trackers.count))
        }
        return found.stableSorted { $0.trackers > $1.trackers }.prefix(Swift.max(0, max)).map(\.person)
    }
}
