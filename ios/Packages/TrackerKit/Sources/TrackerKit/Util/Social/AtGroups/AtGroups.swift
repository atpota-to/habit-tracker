// Atmosphere Groups, the pure part (`src/utils/atgroups.js`; docs/GROUPS.md):
// where a group's spaces are, how one is named, and its profile out of a read
// of its meta space. The other files here hold the roster, what someone's roles
// allow, joining, the records the app writes, and the words. No store and no
// network: `AtGroupService` and `AtGroupStore` are built on these.

import Foundation

public enum AtGroups {
    // MARK: Where its spaces are

    /// `metaSpaceOf`; nil unless given a DID, as are the next two.
    public static func metaSpace(of did: String?) -> String? { space(of: did, AtGrp.meta) }

    /// `membersSpaceOf`.
    public static func membersSpace(of did: String?) -> String? { space(of: did, AtGrp.members) }

    /// `inboxOf`: a person's, where groups write their invites.
    public static func inbox(of did: String?) -> String? { space(of: did, AtGrp.inbox) }

    private static func space(of did: String?, _ type: String) -> String? {
        isDID(did) ? SpaceURI.build(authority: did, type: type, skey: "self") : nil
    }

    /// `groupDidOfSpace`: the authority of a space, whatever its type.
    public static func groupDid(ofSpace uri: String?) -> String? {
        SpaceURI.parse(uri)?.authority
    }

    // MARK: Naming one

    /// `/^did:[a-z]+:[A-Za-z0-9._:%-]+$/`.
    public static func isDID(_ s: String?) -> Bool {
        guard let s, s.utf8.starts(with: "did:".utf8) else { return false }
        let rest = s.utf8.dropFirst(4)
        let method = rest.prefix(while: AtGrp.isLower)
        let id = rest.dropFirst(method.count)
        guard !method.isEmpty, id.first == UInt8(ascii: ":"), id.count > 1 else { return false }
        return id.allSatisfy { isAlphanumeric($0) || "._:%-".utf8.contains($0) }
    }

    /// `HANDLE_RE`: two labels or more, the last beginning with a letter.
    private static func isHandle(_ s: String) -> Bool {
        let labels = s.utf8.split(separator: UInt8(ascii: "."), omittingEmptySubsequences: false)
        guard labels.count > 1, let first = labels.last?.first, !AtGrp.isDigit(first) else { return false }
        return labels.allSatisfy { label in
            guard (1...63).contains(label.count), let first = label.first, let last = label.last else { return false }
            return isAlphanumeric(first) && isAlphanumeric(last)
                && label.allSatisfy { isAlphanumeric($0) || $0 == UInt8(ascii: "-") }
        }
    }

    private static func isAlphanumeric(_ b: UInt8) -> Bool {
        AtGrp.isLower(b) || AtGrp.isUpper(b) || AtGrp.isDigit(b)
    }

    /// `isGroupRef`: how someone could name a group: a DID or a handle, with or
    /// without an @.
    public static func isRef(_ s: String?) -> Bool {
        let v = withoutAt(s)
        return isDID(v) || isHandle(v)
    }

    /// `cleanGroupRef`: what was typed, tidied: "@Crew.Groups.Test " is
    /// "crew.groups.test", and a pasted link to a group's page the group it
    /// names. An escape that can't be read is kept as typed, where the web
    /// throws.
    public static func cleanRef(_ s: String?) -> String {
        let v = withoutAt(s)
        return GoalText.jsLowerCase(linkedGroup(v).flatMap(URIComponent.decode) ?? v)
    }

    /// `.trim().replace(/^@/, '')`.
    private static func withoutAt(_ s: String?) -> String {
        let v = JSText.trim(s ?? "")
        return v.unicodeScalars.first == "@" ? String(v.unicodeScalars.dropFirst()) : v
    }

    /// The first group of `/^https?:\/\/[^?#]*[?&]group=([^&#]+).*$/`. As that
    /// reads it, `group` is the query's first parameter.
    private static func linkedGroup(_ link: String) -> String? {
        let scalars = Array(link.unicodeScalars)
        guard link.utf8.starts(with: "http://".utf8) || link.utf8.starts(with: "https://".utf8) else { return nil }
        let start = link.utf8.starts(with: "https".utf8) ? 8 : 7
        let key = Array("group=".unicodeScalars)
        let end = scalars[start...].firstIndex { $0 == "?" || $0 == "#" } ?? scalars.count
        // `[^?#]*` takes all it can, so the last place that fits is the one read.
        for i in stride(from: min(end, scalars.count - 1), through: start, by: -1)
        where scalars[i] == "?" || scalars[i] == "&" {
            guard scalars[(i + 1)...].starts(with: key) else { continue }
            let value = scalars[(i + 1 + key.count)...].prefix { $0 != "&" && $0 != "#" }
            let rest = scalars[value.endIndex...]
            if !value.isEmpty, !rest.contains(where: { ["\n", "\r", "\u{2028}", "\u{2029}"].contains($0) }) {
                return String(String.UnicodeScalarView(value))
            }
        }
        return nil
    }

    // MARK: Its profile

    /// `profileOf`: the group's name, about and join policy out of a read of
    /// its meta space. Only its own records count: anyone could write one of
    /// the same type in their own repo.
    public static func profile(of records: [SpaceReadRecord], group: String) -> AtGroupProfile {
        func own(_ collection: String) -> JSONObject? {
            let record = records.first { JSText.utf8Equal($0.did, group) && $0.rkey == "self" && $0.collection == collection }
            return jsTruthy(record?.value) ? record?.value?.objectValue ?? [:] : nil
        }
        return AtGroupProfile(about: own(AtGrp.about).map { .init(read: $0) },
                              config: own(AtGrp.config).map { .init(read: $0) })
    }

    /// `groupName`: the name it gives itself, else its handle, else a stand-in
    /// that never pretends.
    public static func name(_ profile: AtGroupProfile?, handle: String?) -> String {
        if let name = profile?.about?.displayName, !name.isEmpty { return name }
        return handle.flatMap { $0.isEmpty ? nil : "@\($0)" } ?? "A group"
    }

    /// The strings of a list, and nothing else in it.
    static func texts(_ v: JSONValue?) -> [String] { v?.arrayValue?.compactMap(\.stringValue) ?? [] }

    /// `String(x || '').trim()`.
    static func tidy(_ v: JSONValue?) -> String {
        JSText.trim(Analytics.truthyString(v) ?? "")
    }
}

/// What a group says about itself, and how people join it. nil halves are
/// records it hasn't written.
public struct AtGroupProfile: Sendable, Hashable, Codable {
    public struct About: Sendable, Hashable {
        public var displayName: String
        public var description: String
        /// http or https only; "" for anything else.
        public var website: String
        /// Anything else, which a save leaves as it is.
        var otherWebsite = ""
        /// Its picture's blob, as the record has it.
        public var avatar: JSONValue?
        /// What the record has that this app doesn't read, for a save to leave
        /// as it is. Never kept on the device: a save reads it again.
        var others: JSONObject = [:]

        public init(displayName: String = "", description: String = "", website: String = "",
                    avatar: JSONValue? = nil) {
            self.displayName = displayName
            self.description = description
            self.website = website
            self.avatar = avatar
        }

        /// From a record, or from what this device kept of one.
        init(read o: JSONObject) {
            let website = o["website"]?.stringValue ?? ""
            self.init(displayName: AtGroups.tidy(o["displayName"]), description: AtGroups.tidy(o["description"]),
                      website: AtGroupProfile.isWebAddress(website) ? website : "",
                      avatar: jsTruthy(o["avatar"]) ? o["avatar"] : nil)
            if self.website.isEmpty { otherWebsite = website }
            others = AtGroups.others(in: o, but: "displayName", "description", "website", "avatar")
        }
    }

    public struct Config: Sendable, Hashable {
        /// `open`, `approval`, `invite`, or one this app doesn't know.
        public var joinPolicy: String?
        /// As `About.others`.
        var others: JSONObject = [:]

        public init(joinPolicy: String? = nil) {
            self.joinPolicy = joinPolicy
        }

        init(read o: JSONObject) {
            self.init(joinPolicy: Analytics.truthyString(o["joinPolicy"]))
            others = AtGroups.others(in: o, but: "joinPolicy")
        }
    }

    public var about: About?
    public var config: Config?

    public init(about: About? = nil, config: Config? = nil) {
        self.about = about
        self.config = config
    }

    /// The policy, when it is one the app knows.
    public var joinPolicy: AtGroupJoinPolicy? { config?.joinPolicy.flatMap(AtGroupJoinPolicy.init) }

    /// The picture's CID (`groupService.js#groupAvatarUrl`).
    public var avatarCid: String? { Self.cid(of: about?.avatar) }

    /// `avatar.ref.$link`, or a `ref` that is the CID itself.
    public static func cid(of avatar: JSONValue?) -> String? {
        let ref = avatar?.objectValue?["ref"]
        let cid = ref?.objectValue?["$link"]?.stringValue ?? ref?.stringValue
        return cid?.isEmpty == false ? cid : nil
    }

    /// `/^https?:\/\//i`.
    static func isWebAddress(_ s: String) -> Bool {
        let start = String(decoding: s.utf8.prefix(8).map { AtGrp.isUpper($0) ? $0 + 32 : $0 }, as: UTF8.self)
        return start.utf8.starts(with: "http://".utf8) || start.utf8.starts(with: "https://".utf8)
    }

    // MARK: Kept on this device

    /// `{ about: { displayName, description, website, avatar } | null, config:
    /// { joinPolicy } | null }`, as `tracker-groups-<did>` holds it: a missing
    /// value is a `null`, never a missing key.
    public var kept: OrderedJSON {
        func text(_ s: String?) -> OrderedJSON { s.map(OrderedJSON.string) ?? .null }
        let about: OrderedJSON = about.map {
            .object([.init("displayName", .string($0.displayName)), .init("description", .string($0.description)),
                     .init("website", .string($0.website)), .init("avatar", $0.avatar.map(OrderedJSON.init) ?? .null)])
        } ?? .null
        return .object([.init("about", about),
                        .init("config", config.map { .object([.init("joinPolicy", text($0.joinPolicy))]) } ?? .null)])
    }

    /// What `kept` wrote. Anything that isn't an object is no profile.
    public init?(kept: JSONValue?) {
        guard let o = kept?.objectValue else { return nil }
        self.init(about: o["about"]?.objectValue.map { About(read: $0) },
                  config: o["config"]?.objectValue.map { Config(joinPolicy: $0["joinPolicy"]?.stringValue) })
    }

    public init(from decoder: any Decoder) throws {
        self = AtGroupProfile(kept: try JSONValue(from: decoder)) ?? AtGroupProfile()
    }

    public func encode(to encoder: any Encoder) throws {
        try kept.json.encode(to: encoder)
    }
}
