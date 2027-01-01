// src/constants/spaces.js (docs/ios/port/01-model.md §3.15, §4.10; verbatim
// at HEAD): the two space types, what each may hold, the policies a space is
// made with and the words every space surface shows. The URI helpers are
// Util/SpaceURI.swift; the leak-rule helpers are 02's Store/Pure/LeakRule.swift.
// `TrackerDestination` (the JS `DESTINATION`) is in Model/Enums.swift.

import Foundation

/// The two `"type": "space"` lexicons (`SPACE_TYPES`).
public enum SpaceType: String, CaseIterable, Sendable {
    case personal, group

    /// `app.ethogram.personal` / `…group`.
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
    /// the personal space holds the two parts, and what the web keeps there
    /// since D-48 (check-ins, the clock, boards, settings), which this app
    /// leaves alone.
    public var collections: [TrackerCollection] {
        switch self {
        case .personal:
            [.number, .time, .list, .dataset, .game, .project, .entry, .folder, .entryPart, .folderPart,
             .checkins, .checkin, .timer, .dashboard, .dashboardWidget, .privateSettings]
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

/// `POLICY`: who may read a space, and whose writes it takes. Every host
/// knows these three (`POLICY_TYPES`); a group's host adds its own,
/// `org.atgrp.policy`. The set is open, so each is an object with a `$type`.
public enum SpacePolicy {
    static let personalType = "com.atproto.personalspace.policy"
    static let memberType = "com.atproto.memberspace.policy"
    static let managedType = "com.atproto.managedspace.policy"
    /// A group host's own.
    static let groupType = "org.atgrp.policy"

    /// Only you, through the apps you authorize: the personal space's.
    public static let personal: JSONObject = ["$type": .string(personalType)]

    /// A list of people: a private group's. Unless told otherwise the space
    /// says its policy and its members to whoever may read it, so that a
    /// member can see who is in it, and any app may ask.
    public static func member(publicRead: Bool = false, publicWrite: Bool = false, allowedApps: [JSONValue] = [],
                              publishPolicy: Bool = true, publishMembers: Bool = true) -> JSONObject {
        var policy: JSONObject = [
            "$type": .string(memberType), "publicRead": .bool(publicRead), "publicWrite": .bool(publicWrite),
            "publishPolicy": .bool(publishPolicy), "publishMembers": .bool(publishMembers),
        ]
        if !allowedApps.isEmpty { policy["allowedApps"] = .array(allowedApps) }
        return policy
    }

    /// Whoever the app that manages it lets in.
    public static func managed(_ app: String, publishPolicy: Bool = false) -> JSONObject {
        ["$type": .string(managedType), "managingApp": .string(app), "publishPolicy": .bool(publishPolicy)]
    }
}

/// `PUBLISHED`: what a space's host writes into its authority's repo there,
/// when the policy says so. Only that copy counts.
public enum SpacePublished {
    public static let policy = "com.atproto.space.policy"
    /// One record per member, whose key is their DID.
    public static let member = "com.atproto.memberspace.member"
}

/// JS `policyLabel(policy)`: the readable name of a policy, by its `$type`.
public func policyLabel(_ policy: JSONObject?) -> String {
    let isPublic = jsTruthy(policy?["publicRead"])
    return switch policy?["$type"]?.stringValue {
    case SpacePolicy.personalType: "Only you"
    case SpacePolicy.memberType: isPublic ? "Anyone" : "Members only"
    case SpacePolicy.managedType: "App-decided"
    case SpacePolicy.groupType: isPublic ? "Anyone" : "By role"
    default: "Unknown"
    }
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
    public static let beta = "Spaces are new across the Atmosphere and may still change."
    public static let unsupported = "Your PDS doesn\u{2019}t serve spaces yet. Everything still works on the public network; this turns on by itself once your host ships support."
}
