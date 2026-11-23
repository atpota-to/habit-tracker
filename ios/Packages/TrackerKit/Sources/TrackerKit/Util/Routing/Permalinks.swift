// utils/permalinks.js (06 §2.22, §3.11): the map between a record's at-uri
// and its path, which keeps every record deep-linkable.
//
//   /profile/:actor                         someone's profile (+ /:tab)
//   /profile/:actor/:nsid/:rkey[/suffix]    a record (a tracker's page)
//   /space/:authority/:type/:skey/:did/:nsid/:rkey[/suffix]
//                                           the same record in an atproto space
//
// `:actor` is a DID (what the app writes) or a handle (what a pasted link
// may carry); `:nsid` is the whole collection NSID. These shapes are public:
// posts, link cards and referral links carry them, so they parse here as
// they parse on the web.
//
// The JS works on UTF-16 code units and Swift's `String` on characters: an
// accent typed after a `/` joins it, so `split(separator: "/")` would not
// cut there. Everything here cuts and compares bytes, which gives the JS's
// answer for any string.

/// The space a record is in: the three parts of its space's URI.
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

/// A record's at-uri, taken apart. `space` is nil for a record in the
/// public repo; `did` is the record's author either way.
public struct SplitURI: Sendable, Hashable {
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
    /// `tab` is the path's third part as written, when it is one of
    /// `Permalinks.profileTabs`. The older names are kept (`activity`,
    /// `people`, `checkins`); the profile maps them onto today's tabs.
    case profile(actor: String, tab: String?)
    /// `suffix` is whatever follows the record key (`history`, `log`, or
    /// anything else a link was written with).
    case record(actor: String, nsid: String, rkey: String, space: SpaceAddress?, suffix: String?)
    /// A record's settings, `…/edit[/:section]`.
    case recordEdit(actor: String, nsid: String, rkey: String, space: SpaceAddress?, section: String?)
}

/// Which composer writes to a record's collection.
public enum ComposerKind: String, Sendable {
    case formComposer, timeEntry, scorecard, logComposer
}

public enum Permalinks {
    /// `PROFILE_TABS`: what may follow `/profile/:actor`. The profile's
    /// three views, its two lists of people, and the three names older
    /// links used. Matched as written: `Trackers` is not one.
    public static let profileTabs: Set<String> = ["trackers", "check-ins", "badges", "followers", "following", "activity", "people", "checkins"]

    private static let slash = UInt8(ascii: "/")

    /// splitAtUri: `at://did/collection/rkey` or its space form, taken
    /// apart; nil for anything else, a bare space URI included.
    public static func splitAtUri(_ uri: String?) -> SplitURI? {
        guard let uri else { return nil }
        if SpaceURI.isSpace(uri) {
            guard let parsed = SpaceURI.parse(uri), let did = parsed.did, let collection = parsed.collection, let rkey = parsed.rkey
            else { return nil }
            return SplitURI(did: did, collection: collection, rkey: rkey,
                            space: SpaceAddress(authority: parsed.authority, type: parsed.type, skey: parsed.skey))
        }
        // /^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/
        let scheme = "at://".utf8
        guard uri.utf8.starts(with: scheme) else { return nil }
        let parts = pieces(uri.utf8.dropFirst(scheme.count))
        guard parts.count == 3, parts.allSatisfy({ !$0.isEmpty }) else { return nil }
        return SplitURI(did: parts[0], collection: parts[1], rkey: parts[2])
    }

    /// recordUri: the at-uri of a record in the public repo, the three
    /// parts joined whatever they are.
    public static func recordUri(actor: String, nsid: String, rkey: String) -> String {
        "at://\(actor)/\(nsid)/\(rkey)"
    }

    /// recordUri: the at-uri of a record, in the public repo or, when
    /// `space` names one, in that space.
    ///
    /// nil only for a record in a space when one of the six parts is empty:
    /// such a URI would not read back, and the JS answers null.
    public static func recordUri(actor: String, nsid: String, rkey: String, space: SpaceAddress?) -> String? {
        guard let space else { return recordUri(actor: actor, nsid: nsid, rkey: rkey) }
        let spaceUri = SpaceURI.build(authority: space.authority, type: space.type, skey: space.skey)
        return SpaceURI.buildRecord(spaceUri: spaceUri, authorDid: actor, collection: nsid, rkey: rkey)
    }

    /// recordPathForUri: the path of a record's page,
    /// `/profile/:did/:nsid/:rkey[/suffix]`, or
    /// `/space/:authority/:type/:skey/:did/:nsid/:rkey[/suffix]` for a
    /// record in a space. nil when the URI is not a record's. No part is
    /// percent-encoded.
    public static func recordPath(forUri uri: String?, suffix: String? = nil) -> String? {
        guard let parts = splitAtUri(uri) else { return nil }
        var tail = "\(parts.collection)/\(parts.rkey)"
        if let suffix, !suffix.isEmpty { tail += "/\(suffix)" }
        if let space = parts.space {
            return "/space/\(space.authority)/\(space.type)/\(space.skey)/\(parts.did)/\(tail)"
        }
        return "/profile/\(parts.did)/\(tail)"
    }

    /// parseRecordRoute: what a `/profile/…` or `/space/…` path names, or
    /// nil when it is neither.
    ///
    /// Slashes at either end and empty parts are passed over. Under
    /// `/space` every part is percent-decoded; under `/profile` only the
    /// actor is, and the collection, the record key and what follows stay
    /// as written. A part that does not decode (`%E0%A4%A`) names nothing:
    /// the answer is nil, never a crash. An actor that reads `edit` in any
    /// case, escaped or not, is nobody: `/profile/edit` is your own
    /// profile's editor.
    public static func parseRecordRoute(_ pathname: String?) -> RecordRoute? {
        let segs = pieces(trimmed(pathname ?? "")).filter { !$0.isEmpty }
        guard let head = segs.first else { return nil }

        if JSText.utf8Equal(head, "space") {
            var decoded: [String] = []
            for seg in segs {
                guard let part = URIComponent.decode(seg) else { return nil }
                decoded.append(part)
            }
            guard decoded.count >= 7 else { return nil }
            let space = SpaceAddress(authority: decoded[1], type: decoded[2], skey: decoded[3])
            let (actor, nsid, rkey) = (decoded[4], decoded[5], decoded[6])
            let suffix = decoded.count > 7 ? decoded[7] : nil
            if let suffix, JSText.utf8Equal(suffix, "edit") {
                return .recordEdit(actor: actor, nsid: nsid, rkey: rkey, space: space, section: decoded.count > 8 ? decoded[8] : nil)
            }
            return .record(actor: actor, nsid: nsid, rkey: rkey, space: space, suffix: suffix)
        }

        guard JSText.utf8Equal(head, "profile"), segs.count >= 2, let actor = URIComponent.decode(segs[1]) else { return nil }
        if isEdit(actor) { return nil }
        if segs.count == 2 { return .profile(actor: actor, tab: nil) }
        if segs.count == 3, profileTabs.contains(where: { JSText.utf8Equal($0, segs[2]) }) {
            return .profile(actor: actor, tab: segs[2])
        }
        guard segs.count >= 4 else { return .profile(actor: actor, tab: nil) }
        let suffix = segs.count > 4 ? segs[4] : nil
        if let suffix, JSText.utf8Equal(suffix, "edit") {
            return .recordEdit(actor: actor, nsid: segs[2], rkey: segs[3], space: nil, section: segs.count > 5 ? segs[5] : nil)
        }
        return .record(actor: actor, nsid: segs[2], rkey: segs[3], space: nil, suffix: suffix)
    }

    /// isFlowPath: whether this page holds input that leaving it would
    /// lose. First run and an overlay with a draft say so themselves
    /// (`firstRun`, `busy`).
    ///
    /// True for a check-in and its summary (`/check-in/:id[/done]`), a
    /// check-in's setup (`/check-ins/:id`), New tracker and every step
    /// under it, your profile's editor (`/profile/edit`, in any case and
    /// escaped), the two flows under `/friends/groups`, and a record's
    /// settings (`…/edit[/:section]`).
    ///
    /// The web's one caller holds back an update of the app while this is
    /// true, which a native app has no use for. Nothing here calls it yet;
    /// it is kept so the two apps read a path the same way.
    public static func isFlowPath(_ pathname: String?, firstRun: Bool = false, busy: Bool = false) -> Bool {
        if firstRun || busy { return true }
        let path = "/\(String(decoding: trimmed(pathname ?? ""), as: UTF8.self))"
        let parts = pieces(path.utf8[...])     // ["", first, second, …]
        func part(_ index: Int, is text: String) -> Bool {
            index < parts.count && JSText.utf8Equal(parts[index], text)
        }

        // "/trackers/new" and anything under it.
        if parts.count >= 3, part(1, is: "trackers"), part(2, is: "new") { return true }
        // /^\/check-in\/[^/]+(\/done)?$/
        if part(1, is: "check-in"), parts.count == 3 || (parts.count == 4 && part(3, is: "done")), !parts[2].isEmpty { return true }
        // /^\/check-ins\/[^/]+$/
        if part(1, is: "check-ins"), parts.count == 3, !parts[2].isEmpty { return true }
        if parts.count == 3, part(1, is: "profile"), let actor = URIComponent.decode(parts[2]), isEdit(actor) { return true }
        if parts.count == 4, part(1, is: "friends"), part(2, is: "groups"), part(3, is: "new") || part(3, is: "new-group") { return true }
        if case .recordEdit? = parseRecordRoute(path) { return true }
        return false
    }

    /// composerForCollection: the composer that writes to a collection: a
    /// dataset's form, a time tracker's session, a game's scorecard, a
    /// list's note. nil for every other collection, a number tracker's and
    /// a project's included. The old `/log` suffix opens the page with that
    /// composer.
    public static func composer(forCollection nsid: String?) -> ComposerKind? {
        guard let nsid else { return nil }
        let composers: [(TrackerCollection, ComposerKind)] = [
            (.dataset, .formComposer), (.time, .timeEntry), (.game, .scorecard), (.list, .logComposer),
        ]
        return composers.first { JSText.utf8Equal($0.0.nsid, nsid) }?.1
    }

    // MARK: Bytes

    /// `actor.toLowerCase() === 'edit'`. Only the four ASCII letters lower
    /// to these: a dotted capital I becomes two code points, never `i`.
    private static func isEdit(_ actor: String) -> Bool {
        let bytes = Array(actor.utf8)
        return bytes.count == 4 && zip(bytes, "edit".utf8).allSatisfy { $0 | 0x20 == $1 && $0 >= 65 }
    }

    /// `path.replace(/^\/+|\/+$/g, '')`: the path without the slashes at
    /// its two ends.
    private static func trimmed(_ path: String) -> Substring.UTF8View {
        var bytes = path.utf8[...]
        while bytes.first == slash { bytes = bytes.dropFirst() }
        while bytes.last == slash { bytes = bytes.dropLast() }
        return bytes
    }

    /// JS `text.split('/')`: every piece, the empty ones kept. The cut is
    /// at an ASCII byte, which never falls inside a character's UTF-8.
    private static func pieces(_ text: Substring.UTF8View) -> [String] {
        text.split(separator: slash, omittingEmptySubsequences: false).map { String(decoding: $0, as: UTF8.self) }
    }
}
