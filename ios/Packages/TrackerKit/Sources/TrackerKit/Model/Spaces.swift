// src/constants/spaces.js (docs/ios/port/01-model.md §3.15, §4.10; verbatim
// at HEAD): the two space types, what each may hold, the simplespace policy
// objects and the words every space surface shows. The URI helpers are
// Util/SpaceURI.swift; the leak-rule helpers are 02's Store/Pure/LeakRule.swift.
// `TrackerDestination` (the JS `DESTINATION`) is in Model/Enums.swift.

import Foundation

/// The two `"type": "space"` lexicons (`SPACE_TYPES`).
public enum SpaceType: String, CaseIterable, Sendable {
    case personal, group

    /// `to.atpota.tracker.personal` / `…group`.
    public var nsid: String { "\(trackerNS).\(rawValue)" }

    /// The type for a full NSID (code units); nil for any other.
    public init?(nsid: String) {
        guard let match = SpaceType.allCases.first(where: { JSText.utf8Equal($0.nsid, nsid) }) else { return nil }
        self = match
    }

    /// The declaration's key rule: one personal space (`self`), a group per TID.
    public var keyRule: String { self == .personal ? "literal:self" : "tid" }

    public var displayName: String { self == .personal ? "Private tracking" : "Tracker group" }

    /// `SPACE_COLLECTIONS[type]`, in the JS (and the lexicon's) order. Only
    /// the personal space holds the two parts.
    public var collections: [TrackerCollection] {
        switch self {
        case .personal:
            [.number, .time, .list, .dataset, .game, .project, .entry, .folder, .entryPart, .folderPart]
        case .group:
            [.challenge, .challengeParticipant, .number, .time, .list, .dataset, .game, .project, .entry, .folder,
             .comment]
        }
    }
}

/// `PERSONAL_SKEY`: the personal space's key.
public let personalSkey = "self"

/// JS `spaceAcceptsCollection(spaceType, collection)` over the two NSIDs:
/// false for a space type that isn't ours.
public func spaceAcceptsCollection(_ spaceType: String?, _ collection: String) -> Bool {
    guard let spaceType, let type = SpaceType(nsid: spaceType) else { return false }
    return type.collections.contains { JSText.utf8Equal($0.nsid, collection) }
}

/// `POLICY`: a space's read policy objects.
public enum SpacePolicy {
    public static let `public`: JSONObject = ["$type": "com.atproto.simplespace.defs#publicPolicy"]
    public static let memberList: JSONObject = ["$type": "com.atproto.simplespace.defs#memberListPolicy"]
    public static func managingApp(_ app: String) -> JSONObject {
        ["$type": "com.atproto.simplespace.defs#managingAppPolicy", "managingApp": .string(app)]
    }
}

/// `APP_ACCESS`: which apps may read a space.
public enum AppAccess {
    public static let open: JSONObject = ["$type": "com.atproto.simplespace.defs#open"]
    public static func allowList(_ allowed: JSONValue) -> JSONObject {
        ["$type": "com.atproto.simplespace.defs#allowList", "allowed": allowed]
    }
}

/// JS `policyLabel(policy)`: the readable name of a policy object, by the
/// end of its `$type` (code units). A missing or non-string `$type` is
/// "Unknown" (the JS throws on a truthy non-string; nothing writes one).
public func policyLabel(_ policy: JSONObject?) -> String {
    let type = Array((policy?["$type"]?.stringValue ?? "").utf8)
    func ends(_ suffix: String) -> Bool { type.reversed().starts(with: Array(suffix.utf8).reversed()) }
    if ends("#publicPolicy") { return "Anyone" }
    if ends("#memberListPolicy") { return "Members only" }
    if ends("#managingAppPolicy") { return "App-decided" }
    return "Unknown"
}

/// `SPACE_COPY`, verbatim (U+2019 in "isn’t" and "doesn’t").
public enum SpaceCopy {
    public static let publicLabel = "Public network"
    public static let publicSub = "Saved to your public repo. On the firehose, like a Bluesky post."
    public static let personalLabel = "Private space"
    public static let personalSub = "Saved to a permissioned repo on your PDS. Off the firehose."
    public static let groupLabel = "Group space"
    public static let groupSub = "Only members of the group can read it."
    /// The one sentence every surface offering a space must show.
    public static let notEncrypted = "A space limits who can ask for the data. It isn\u{2019}t encrypted: the server that hosts your account, and any app you sign in to, can still read it."
    public static let alpha = "Spaces are still alpha across the Atmosphere. Treat anything you put in one as testable, not durable."
    public static let unsupported = "Your PDS doesn\u{2019}t serve spaces yet. Everything still works on the public network; this turns on by itself once your host ships support."
}
