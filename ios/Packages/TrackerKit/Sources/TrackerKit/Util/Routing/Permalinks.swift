// Record permalinks (docs/ios/port/06-utils-social.md §2.22, §3.11;
// `src/utils/permalinks.js`): the at:// URI and path of a record, each way,
// and the "is this page a flow" rule. The shapes are kept exactly, because
// they have been shared in posts, share cards and invite links:
//
//   /profile/:actor                         someone's profile (+ /:tab)
//   /profile/:actor/:nsid/:rkey[/suffix]    a record (a tracker's page)
//   /space/:authority/:type/:skey/:did/:nsid/:rkey[/suffix]
//                                           the same record in a space

import Foundation

/// The space a record is kept in: the first three parts after `/space/`.
public struct SpaceAddress: Sendable, Hashable, Codable {
    public var authority: String
    public var type: String
    public var skey: String

    public init(authority: String, type: String, skey: String) {
        self.authority = authority
        self.type = type
        self.skey = skey
    }
}

/// `splitAtUri`'s result: a record URI's parts, and its space when it has one.
public struct SplitURI: Sendable, Hashable {
    /// The author's DID, in a space too.
    public var did: String
    public var collection: String
    public var rkey: String
    public var space: SpaceAddress?

    public init(did: String, collection: String, rkey: String, space: SpaceAddress? = nil) {
        self.did = did
        self.collection = collection
        self.rkey = rkey
        self.space = space
    }
}

/// What a `/profile/…` or `/space/…` path names.
public enum RecordRoute: Sendable, Hashable {
    /// Someone's profile. The tab is as written (the older names kept):
    /// `FriendsProfile.profileTab` maps it.
    case profile(actor: String, tab: String?)
    /// A record; any suffix is kept.
    case record(actor: String, nsid: String, rkey: String, space: SpaceAddress?, suffix: String?)
    /// `…/edit[/:section]`.
    case recordEdit(actor: String, nsid: String, rkey: String, space: SpaceAddress?, section: String?)
}

/// Which composer writes to a tracker's collection.
public enum ComposerKind: String, Sendable { case formComposer, timeEntry, scorecard, logComposer }

public enum Permalinks {
    /// `PROFILE_TABS`: the tabs `/profile/:actor/:tab` takes, today's and the
    /// older names. Case-sensitive.
    public static let profileTabs: Set<String> = [
        "trackers", "check-ins", "badges", "followers", "following", "activity", "people", "checkins",
    ]

    /// The first word of a space record's path. An address has no such part:
    /// it begins `at:space/` (`SpaceURI.prefix`).
    private static let spaceWord = "space"

    /// `splitAtUri`: nil when it isn't a record's URI (a bare space among them).
    public static func splitAtUri(_ uri: String?) -> SplitURI? {
        guard let uri else { return nil }
        if SpaceURI.isSpace(uri) {
            guard let p = SpaceURI.parse(uri), let did = p.did, let collection = p.collection, let rkey = p.rkey
            else { return nil }
            return SplitURI(did: did, collection: collection, rkey: rkey,
                            space: SpaceAddress(authority: p.authority, type: p.type, skey: p.skey))
        }
        guard PathText.hasPrefix(uri, "at://") else { return nil }
        let parts = PathText.segments(String(decoding: uri.utf8.dropFirst(5), as: UTF8.self))
        guard parts.count == 3, parts.allSatisfy({ !$0.isEmpty }) else { return nil }
        return SplitURI(did: parts[0], collection: parts[1], rkey: parts[2])
    }

    /// `recordUri`: a record's address, public or in `space`. (A space with
    /// an empty part, which no route holds, gives `""` where the JS gives null.)
    public static func recordUri(actor: String, nsid: String, rkey: String, space: SpaceAddress? = nil) -> String {
        guard let space else { return "at://\(actor)/\(nsid)/\(rkey)" }
        return SpaceURI.buildRecord(
            spaceUri: SpaceURI.build(authority: space.authority, type: space.type, skey: space.skey),
            authorDid: actor, collection: nsid, rkey: rkey) ?? ""
    }

    /// `recordPathForUri`: a record's permalink, its parts not encoded; nil
    /// when the URI isn't a record's.
    public static func recordPath(forUri uri: String?, suffix: String? = nil) -> String? {
        guard let p = splitAtUri(uri) else { return nil }
        let end = suffix.map { $0.isEmpty ? "" : "/\($0)" } ?? ""
        let tail = "\(p.did)/\(p.collection)/\(p.rkey)\(end)"
        guard let space = p.space else { return "/profile/\(tail)" }
        return "/\(spaceWord)/\(space.authority)/\(space.type)/\(space.skey)/\(tail)"
    }

    /// `parseRecordRoute`: nil when the path is neither form, or a segment it
    /// decodes is a malformed escape. A profile's form decodes the actor only;
    /// a space's decodes every part.
    public static func parseRecordRoute(_ pathname: String?) -> RecordRoute? {
        let segs = PathText.segments(PathText.trimmed(pathname ?? "")).filter { !$0.isEmpty }
        guard let first = segs.first else { return nil }
        if PathText.same(first, spaceWord) {
            var decoded: [String] = []
            for seg in segs {
                guard let word = URIComponent.decode(seg) else { return nil }
                decoded.append(word)
            }
            guard decoded.count >= 7 else { return nil }
            let space = SpaceAddress(authority: decoded[1], type: decoded[2], skey: decoded[3])
            return route(actor: decoded[4], nsid: decoded[5], rkey: decoded[6], space: space, rest: decoded.dropFirst(7))
        }
        guard PathText.same(first, "profile"), segs.count >= 2, let actor = URIComponent.decode(segs[1]) else { return nil }
        // /profile/edit is your own profile's editor, in any case and escape.
        if isEdit(actor) { return nil }
        if segs.count == 2 { return .profile(actor: actor, tab: nil) }
        if segs.count == 3 {
            return .profile(actor: actor, tab: profileTabs.contains(where: { PathText.same($0, segs[2]) }) ? segs[2] : nil)
        }
        return route(actor: actor, nsid: segs[2], rkey: segs[3], space: nil, rest: segs.dropFirst(4))
    }

    private static func route(actor: String, nsid: String, rkey: String, space: SpaceAddress?,
                              rest: ArraySlice<String>) -> RecordRoute {
        let suffix = rest.first
        if let suffix, PathText.same(suffix, "edit") {
            return .recordEdit(actor: actor, nsid: nsid, rkey: rkey, space: space, section: rest.dropFirst().first)
        }
        return .record(actor: actor, nsid: nsid, rkey: rkey, space: space, suffix: suffix)
    }

    /// `word.toLowerCase() === 'edit'`.
    static func isEdit(_ word: String) -> Bool { PathText.same(GoalText.jsLowerCase(word), "edit") }

    /// `isFlowPath`: does this page hold input that leaving it would lose?
    /// Its one web caller defers an app update; kept for parity (06 §2.22).
    public static func isFlowPath(_ pathname: String?, firstRun: Bool = false, busy: Bool = false) -> Bool {
        if firstRun || busy { return true }
        let p = PathText.rooted(pathname ?? "")
        if p == Paths.newTrackerPath || PathText.hasPrefix(p, Paths.newTrackerPath + "/") { return true }
        let segs = PathText.segments(p)
        if segs.count == 3 || segs.count == 4, segs[1] == "check-in", !segs[2].isEmpty {
            if segs.count == 3 || segs[3] == "done" { return true }
        }
        if segs.count == 3, segs[1] == "check-ins", !segs[2].isEmpty { return true }
        if segs.count == 3, segs[1] == "profile", let word = URIComponent.decode(segs[2]), isEdit(word) { return true }
        if p == Paths.newChallengePath || p == Paths.newGroupPath { return true }
        if case .recordEdit? = parseRecordRoute(p) { return true }
        return false
    }

    /// `composerForCollection`: what the old `/log` suffix opens over a
    /// tracker's page; nil for a number, a project and anything else.
    public static func composer(forCollection nsid: String?) -> ComposerKind? {
        switch nsid.flatMap(TrackerCollection.init(nsid:)) {
        case .dataset?: .formComposer
        case .time?: .timeEntry
        case .game?: .scorecard
        case .list?: .logComposer
        default: nil
        }
    }
}
