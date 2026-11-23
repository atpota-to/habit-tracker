// constants/spaces.js (01 §3.15, §4.10): the app's two space types and the
// vocabulary around them. atproto Spaces is permissioned data (proposal
// 0016, alpha); docs/SPACES.md has the whole of it.
//
// The two declarations are `lexicons/to.atpota.tracker.personal.json` and
// `…group.json`. They are the source of truth, and `SpaceType` is this
// app's copy of them, as `TrackerCollection` is of the record lexicons.
// `SpacesTests` reads both files and `spaces.js` itself
// (`js-model-spaces.json`).
//
// The URIs of a space and of a record in one are `Util/SpaceURI.swift`.
// `DESTINATION`, where a new tracker goes, is `TrackerDestination`
// (`Model/Enums.swift`).

/// `SPACE_TYPES`: the kinds of space this app makes. A case's raw value is
/// what follows the namespace in the type's NSID.
public enum SpaceType: String, CaseIterable, Sendable {
    /// One private space per account, at the key `self`.
    case personal
    /// A shared space per group, at a TID.
    case group

    /// `to.atpota.tracker.<raw value>`.
    public var nsid: String {
        "\(trackerNS).\(rawValue)"
    }

    /// The type with this NSID, or nil for another app's space type and for
    /// anything else.
    public init?(nsid: String) {
        // On bytes, as `TrackerCollection(nsid:)`.
        let prefix = "\(trackerNS)."
        guard nsid.utf8.starts(with: prefix.utf8) else { return nil }
        self.init(rawValue: String(decoding: nsid.utf8.dropFirst(prefix.utf8.count), as: UTF8.self))
    }

    /// The declaration's `key`: how a space of this type is keyed.
    public var keyRule: String {
        switch self {
        case .personal: "literal:self"
        case .group: "tid"
        }
    }

    /// The declaration's `name`, which an account's host shows on the
    /// consent screen.
    public var displayName: String {
        switch self {
        case .personal: "Private tracking"
        case .group: "Tracker group"
        }
    }

    /// `SPACE_COLLECTIONS`: the collections a space of this type takes, in
    /// the declaration's order. The OAuth `space:` grant names this set, so
    /// a collection that is not here cannot be written into the space.
    public var collections: [TrackerCollection] {
        switch self {
        case .personal:
            [.number, .time, .list, .dataset, .game, .project, .entry, .folder]
        case .group:
            [.challenge, .challengeParticipant, .number, .time, .list, .dataset, .game, .project, .entry, .folder, .comment]
        }
    }
}

/// `PERSONAL_SKEY`: the key of the one personal space.
public let personalSkey = "self"

/// spaces.js#spaceAcceptsCollection: whether a record of this collection
/// can be written into a space of this type. Both are NSIDs. False for a
/// space type that is not this app's, and for nil.
///
/// A record follows its parent into a space only where this is true
/// (`inferSpace`): a comment on a tracker in a personal space stays out of
/// it, because that type declares no comments.
public func spaceAcceptsCollection(_ spaceType: String?, _ collection: String) -> Bool {
    guard let spaceType, let type = SpaceType(nsid: spaceType) else { return false }
    return type.collections.contains { JSText.utf8Equal($0.nsid, collection) }
}

/// `POLICY`: who may read a space. `com.atproto.simplespace` is the
/// space-management every PDS has to support, and a policy is an open
/// union, so each is an object with a `$type`.
public enum SpacePolicy {
    public static let `public`: JSONObject = ["$type": "com.atproto.simplespace.defs#publicPolicy"]
    public static let memberList: JSONObject = ["$type": "com.atproto.simplespace.defs#memberListPolicy"]

    /// A policy that leaves the decision to an app, named by its DID.
    public static func managingApp(_ app: String) -> JSONObject {
        ["$type": "com.atproto.simplespace.defs#managingAppPolicy", "managingApp": .string(app)]
    }
}

/// `APP_ACCESS`: which apps may open a space.
public enum AppAccess {
    public static let open: JSONObject = ["$type": "com.atproto.simplespace.defs#open"]

    /// Only the apps in `allowed`, written as it is given.
    public static func allowList(_ allowed: JSONValue) -> JSONObject {
        ["$type": "com.atproto.simplespace.defs#allowList", "allowed": allowed]
    }
}

/// spaces.js#policyLabel: the name of a policy object, for a settings row:
/// `Anyone`, `Members only`, `App-decided`, or `Unknown` for any other
/// object and for nil.
///
/// It goes by how `$type` ends. Where `$type` is not a string, the JS
/// either reads `Unknown` (a falsy value) or throws (anything else); this
/// is `Unknown` for both.
public func policyLabel(_ policy: JSONObject?) -> String {
    let type = policy?["$type"]?.stringValue ?? ""
    // On bytes, as JS `endsWith` goes by code unit. Each ending starts with
    // `#`, so a match cannot begin inside a character.
    func ends(with ending: String) -> Bool {
        type.utf8.count >= ending.utf8.count && type.utf8.suffix(ending.utf8.count).elementsEqual(ending.utf8)
    }
    if ends(with: "#publicPolicy") { return "Anyone" }
    if ends(with: "#memberListPolicy") { return "Members only" }
    if ends(with: "#managingAppPolicy") { return "App-decided" }
    return "Unknown"
}

/// `SPACE_COPY`: the words about where a tracker's data goes.
///
/// A space is an access perimeter and not encryption: the server that hosts
/// the account, and every app a member signs in to, reads it in clear. Each
/// of these strings is true of that, and none may be reworded to say
/// more. `notEncrypted` is the one sentence every surface that offers a
/// space has to show, as it is (D-8, 00 I-1).
public enum SpaceCopy {
    public static let publicLabel = "Public network"
    public static let publicSub = "Saved to your public repo. On the firehose, like a Bluesky post."
    public static let personalLabel = "Private space"
    public static let personalSub = "Saved to a permissioned repo on your PDS. Off the firehose."
    public static let groupLabel = "Group space"
    public static let groupSub = "Only members of the group can read it."
    /// The apostrophe in `isn’t` is U+2019, as in the JS.
    public static let notEncrypted =
        "A space limits who can ask for the data. It isn\u{2019}t encrypted: the server that hosts your account, and any app you sign in to, can still read it."
    public static let alpha =
        "Spaces are alpha software on the AT Protocol side. Treat anything you put in one as testable, not durable."
    /// The apostrophe in `doesn’t` is U+2019.
    public static let unsupported =
        "Your PDS doesn\u{2019}t serve spaces yet. Everything still works on the public network; this turns on by itself once your host ships support."
}
