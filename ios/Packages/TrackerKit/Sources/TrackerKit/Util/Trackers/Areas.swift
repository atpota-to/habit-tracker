// Areas (D-27, P8.4; docs/ios/port/08-utils-privacy-areas.md §2.4, §3.5,
// vectors §5.4; `src/utils/areas.js`): a folder with a page of its own. The UI
// says Area; the record, the collection and the code keep `folder`. This file
// holds which folders are areas, the private part, the join, what may join and
// what an edit writes; its extensions hold the words (`Areas+Words`) and the
// templates with first run's areas (`Areas+Templates`).
//
// A public folder can never name a record kept in a space (the leak rule), so
// an area that holds trackers from the owner's personal space keeps its WHOLE
// order in a private part there: a `to.atpota.tracker.folderPart` with the
// folder's rkey. The part names the folder; the folder never names its part.
//
// The join rule (`joinedOrder`, `areaMembers`): the part's order wins; a PUBLIC
// URI it lists counts only while the folder still lists it (so a public member
// removed on a device that couldn't read the part stays removed), a URI in the
// owner's personal space while it is a member at all; then the folder's other
// members follow in the folder's order. With no part, the folder's order.
//
// `members` is read raw: an item is a URI or an object with a `uri`, any other
// is dropped, and a `members` that isn't an array reads as none (C-173). URIs
// compare by code unit, as the JS's do.

import Foundation

/// What an area's member is drawn as.
public enum AreaMemberKind: String, Sendable, Hashable, CaseIterable { case tracker, project, challenge }

/// A member drawn, or one Add offers.
public struct AreaMember: Sendable, Hashable {
    public let uri: String
    public let kind: AreaMemberKind
    /// nil only for a challenge not held here: one you joined is read on its
    /// own, and a challenge is never dropped for not being known.
    public let record: RepoRecord?
    /// Kept in the owner's personal space.
    public let isPrivate: Bool

    public init(uri: String, kind: AreaMemberKind, record: RepoRecord?, isPrivate: Bool) {
        self.uri = uri
        self.kind = kind
        self.record = record
        self.isPrivate = isPrivate
    }
}

/// An area's members by the join rule.
public struct AreaMembers: Sendable, Hashable {
    /// In the area's order: each tracker the store holds (archived ones too)
    /// and every challenge.
    public var members: [AreaMember]
    /// What an edit starts from and saves: the members' URIs, with the
    /// unavailable ones kept in their slots.
    public var order: [String]
    /// Trackers that are gone, dropped from `order`.
    public var missing: [String]
    /// Trackers in the personal space that aren't held while its trackers
    /// haven't been read whole: a failed or missing read is never read as gone.
    public var unavailable: [String]
    /// A part of this folder's was joined.
    public var hasPart: Bool

    public var partUnavailable: Bool { !unavailable.isEmpty }

    public static let empty = AreaMembers()

    public init(members: [AreaMember] = [], order: [String] = [], missing: [String] = [],
                unavailable: [String] = [], hasPart: Bool = false) {
        self.members = members
        self.order = order
        self.missing = missing
        self.unavailable = unavailable
        self.hasPart = hasPart
    }
}

/// An edit's order, cut for writing.
public struct MembersSplit: Sendable, Hashable {
    /// The public URIs in order: what the folder gets, never a space URI.
    public var folderMembers: [String]
    /// The whole order when any member is private; nil unless `part` is `.put`.
    public var partMembers: [String]?
    /// `.put` writes the part with `partMembers`; `.delete` deletes the part
    /// held (no member is private; never one that wasn't read); `.keep` leaves
    /// any part as it is (none can be written here). Never `.noPart`.
    public var part: PartAction
    /// Space URIs neither record may name: another space's, or the personal
    /// space's where no part can be written.
    public var dropped: [String]

    public init(folderMembers: [String], partMembers: [String]?, part: PartAction, dropped: [String]) {
        self.folderMembers = folderMembers
        self.partMembers = partMembers
        self.part = part
        self.dropped = dropped
    }
}

/// Whether an area's part may be written now.
public enum AreaPartGate: String, Sendable, Hashable, CaseIterable {
    /// A part is held for the area, or the personal space's were read whole.
    case ready
    /// Neither yet: a part written from what this device knows could clobber
    /// another device's.
    case loading
    /// Spaces don't work here, or there is no personal space.
    case unavailable

    /// Why the part waits; nil when it doesn't.
    public var hold: PartsHold? {
        switch self {
        case .ready: nil
        case .loading: .loading
        case .unavailable: .unavailable
        }
    }
}

public enum Areas {
    // MARK: Which folders are areas (2.4.2)

    /// `isAreaFolder(folder, { did })`: a public folder record, in `did`'s
    /// repo when given. A group's descriptor (the folder inside a space that
    /// names the group) never is, nor any other folder kept in a space.
    public static func isAreaFolder(_ folder: FolderRef?, did: String? = nil) -> Bool {
        guard let folder, !TrackerList.isSpaceDescriptor(folder), let p = publicFolder(folder.uri) else { return false }
        guard let did, !did.isEmpty else { return true }
        return JSText.utf8Equal(p.did, did)
    }

    /// `areaFolders(folders, { did })`: the folders that are areas, in their
    /// order.
    public static func areaFolders(_ folders: [FolderRef]?, did: String? = nil) -> [FolderRef] {
        (folders ?? []).filter { isAreaFolder($0, did: did) }
    }

    /// `areaPath(folder)`: an area's page, its folder's permalink; nil for
    /// anything that isn't an area (a folder in a space never gets one).
    public static func areaPath(_ folder: FolderRef?) -> String? {
        guard let folder, !TrackerList.isSpaceDescriptor(folder) else { return nil }
        return areaPath(uri: folder.uri)
    }

    /// `areaPath(uri)`.
    public static func areaPath(uri: String?) -> String? {
        publicFolder(uri) == nil ? nil : Permalinks.recordPath(forUri: uri)
    }

    // MARK: The private part (2.4.3)

    /// `isFolderPartRow(part, { did })`: a well-formed part: kept in its
    /// folder owner's personal space (and `did`'s, when given), naming a
    /// public folder with its own rkey, with a `members` array. Anything else
    /// is ignored.
    public static func isFolderPartRow(_ part: FolderPartRef?, did: String? = nil) -> Bool {
        guard let part, part.value["members"]?.arrayValue != nil,
              let folder = publicFolder(part.value["folder"]?.stringValue) else { return false }
        if let did, !did.isEmpty, !JSText.utf8Equal(folder.did, did) { return false }
        guard let rkey = nonEmpty(part.rkey) ?? SpaceURI.rkeyOf(part.uri),
              hasText(rkey), JSText.utf8Equal(rkey, folder.rkey) else { return false }
        let own = SpaceURI.parse(part.uri)
        if !part.uri.isEmpty, own == nil { return false }
        if let collection = own?.collection, !JSText.utf8Equal(collection, TrackerCollection.folderPart.nsid) { return false }
        if let author = own?.did, !JSText.utf8Equal(author, folder.did) { return false }
        return FieldPrivacy.isPersonalSpaceURI(nonEmpty(part.space) ?? own?.spaceUri, did: folder.did)
    }

    /// `folderPartOf(parts, folder)`: the well-formed part held for a folder.
    public static func folderPartOf(_ parts: [FolderPartRef]?, _ folder: FolderRef?) -> FolderPartRef? {
        folderPartOf(parts, folderURI: folder?.uri)
    }

    /// `folderPartOf(parts, uri)`.
    public static func folderPartOf(_ parts: [FolderPartRef]?, folderURI: String?) -> FolderPartRef? {
        guard let folderURI, publicFolder(folderURI) != nil else { return nil }
        return parts?.first { names($0, folderURI) && isFolderPartRow($0) }
    }

    /// `folderPartUri(partSpace, folder)`: a part's own URI, in `partSpace`
    /// (the folder owner's personal space) under the folder's rkey; nil
    /// otherwise.
    public static func folderPartURI(partSpace: String?, folderURI: String?) -> String? {
        guard let folder = publicFolder(folderURI), FieldPrivacy.isPersonalSpaceURI(partSpace, did: folder.did) else { return nil }
        return SpaceURI.buildRecord(spaceUri: SpaceURI.spaceOf(partSpace) ?? partSpace, authorDid: folder.did,
                                    collection: TrackerCollection.folderPart.nsid, rkey: folder.rkey)
    }

    /// `folderPartFor(folder, members, { now, prior })`: the part record for
    /// an area's order: its public URIs and those in the folder owner's
    /// personal space, never another space's. nil when the folder isn't a
    /// public one or no member is private (no part is needed). `prior` is the
    /// record it replaces: its `createdAt` is kept, and every write stamps
    /// `updatedAt`, so a newer copy from another device wins.
    public static func folderPartFor(folderURI: String?, members: [String]?, now: Date,
                                     prior: JSONObject? = nil) -> JSONObject? {
        guard let folderURI, let did = publicFolder(folderURI)?.did else { return nil }
        let list = dedupe(members ?? []).filter { !SpaceURI.isSpace($0) || inPersonal($0, of: did) }
        guard list.contains(where: { SpaceURI.isSpace($0) }) else { return nil }
        let at = ISOTime.string(now)
        let created = prior?["createdAt"]?.stringValue
        return [
            "$type": .string(TrackerCollection.folderPart.nsid),
            "folder": .string(folderURI),
            "members": .array(list.map(JSONValue.string)),
            "createdAt": .string(created.flatMap { hasText($0) ? $0 : nil } ?? at),
            "updatedAt": .string(at),
        ]
    }

    // MARK: The join (2.4.4)

    /// `joinedOrder(folder, part)`: the area's order by the join rule, with
    /// nothing checked against what exists. One in the owner's personal space
    /// that a folder written before the leak rule lists is read as the part's,
    /// so the next save moves it there. A part that isn't this folder's is no
    /// part. Never a URI in any other space.
    public static func joinedOrder(_ folder: FolderRef?, part: FolderPartRef? = nil) -> [String] {
        let did = publicFolder(folder?.uri)?.did
        let listed = memberURIs(folder?.value["members"])
        let inFolder = Set(listed.map(CodeUnits.init))
        var out: [String] = []
        if let part, isPart(part, of: folder) {
            out = memberURIs(part.value["members"]).filter {
                SpaceURI.isSpace($0) ? inPersonal($0, of: did) : inFolder.contains(CodeUnits($0))
            }
        }
        out += listed.filter { !SpaceURI.isSpace($0) || inPersonal($0, of: did) }
        return dedupe(out)
    }

    /// `areaMembers(folder, part, { trackers, challenges, privateRead })`: the
    /// area's members by the join rule. `trackers` is the store's (space
    /// trackers too), `challenges` the challenge records known. `privateRead`:
    /// the personal space's trackers were read whole this session, so one it
    /// doesn't hold is gone; leave it false where spaces don't work, while the
    /// probe or the read is out, or after a failed read.
    public static func areaMembers(_ folder: FolderRef?, part: FolderPartRef? = nil, trackers: [TrackerRef] = [],
                                   challenges: [ChallengeRef] = [], privateRead: Bool = false) -> AreaMembers {
        areaMembers(folder, part: part, known: Known(trackers: trackers, challenges: challenges), privateRead: privateRead)
    }

    /// The records an area may name, by URI: made once for a list of areas.
    struct Known {
        fileprivate let trackers: [CodeUnits: TrackerRef]
        fileprivate let challenges: [CodeUnits: ChallengeRef]

        init(trackers: [TrackerRef], challenges: [ChallengeRef]) {
            self.trackers = Areas.lastByURI(trackers)
            self.challenges = Areas.lastByURI(challenges)
        }
    }

    static func areaMembers(_ folder: FolderRef?, part: FolderPartRef?, known: Known, privateRead: Bool) -> AreaMembers {
        let did = publicFolder(folder?.uri)?.did
        var out = AreaMembers(hasPart: part.map { isPart($0, of: folder) } ?? false)
        for uri in joinedOrder(folder, part: part) {
            let isPrivate = inPersonal(uri, of: did)
            if !isPrivate, FolderMembers.isChallengeUri(uri) {
                out.members.append(AreaMember(uri: uri, kind: .challenge, record: known.challenges[CodeUnits(uri)], isPrivate: false))
                out.order.append(uri)
            } else if let t = known.trackers[CodeUnits(uri)] {
                out.members.append(AreaMember(uri: uri, kind: kind(t), record: t, isPrivate: isPrivate))
                out.order.append(uri)
            } else if isPrivate, !privateRead {
                out.unavailable.append(uri)
                out.order.append(uri)
            } else {
                out.missing.append(uri)
            }
        }
        return out
    }

    /// `areasWith(uri, folders, parts)`: the areas whose joined order holds
    /// `uri`: a public tracker through its folder, one in the personal space
    /// through the folder's part.
    public static func areasWith(_ uri: String?, folders: [FolderRef]?, parts: [FolderPartRef] = []) -> [FolderRef] {
        guard let uri, hasText(uri) else { return [] }
        return areaFolders(folders).filter { folder in
            joinedOrder(folder, part: folderPartOf(parts, folder)).contains { JSText.utf8Equal($0, uri) }
        }
    }

    // MARK: Adding (2.4.5)

    /// `canJoinArea(tracker, { partSpace })`: may it be one of an area's
    /// members? A public one always; one kept in `partSpace` (the owner's
    /// personal space, passed only where its part can be written); never one
    /// in a group's space, which neither record can name.
    public static func canJoinArea(_ tracker: TrackerRef?, partSpace: String? = nil) -> Bool {
        canJoin(uri: tracker?.uri, space: tracker?.space, partSpace: partSpace)
    }

    /// `canJoinArea({ uri }, { partSpace })`.
    public static func canJoinArea(uri: String?, partSpace: String? = nil) -> Bool {
        canJoin(uri: uri, space: nil, partSpace: partSpace)
    }

    /// `areaCandidates(order, { trackers, challenges, partSpace, query })`:
    /// what Add offers: the live trackers that may join and the public
    /// challenges (your own and the ones you joined) not in `order` yet,
    /// matching `query` as Trackers' search does, trackers first, each list in
    /// its own order.
    public static func areaCandidates(order: [String], trackers: [TrackerRef] = [], challenges: [ChallengeRef] = [],
                                      partSpace: String? = nil, query: String = "") -> [AreaMember] {
        var inArea = Set(order.map(CodeUnits.init))
        var out: [AreaMember] = []
        for t in trackers where isLive(t) && canJoinArea(t, partSpace: partSpace) && TrackerList.matchesQuery(t, query) {
            guard inArea.insert(CodeUnits(t.uri)).inserted else { continue }
            out.append(AreaMember(uri: t.uri, kind: kind(t), record: t, isPrivate: inSpace(t)))
        }
        for c in challenges where !SpaceURI.isSpace(c.uri) && FolderMembers.isChallengeUri(c.uri)
            && TrackerList.matchesQuery(c, query) {
            guard inArea.insert(CodeUnits(c.uri)).inserted else { continue }
            out.append(AreaMember(uri: c.uri, kind: .challenge, record: c, isPrivate: false))
        }
        return out
    }

    // MARK: Writing (2.4.6)

    /// `splitMembers(order, { partSpace })`: an edit's order, cut into what
    /// the public folder and its private part get. `partSpace` is the owner's
    /// personal space; anything else is taken as none.
    public static func splitMembers(_ order: [String], partSpace: String? = nil) -> MembersSplit {
        let space = FieldPrivacy.isPersonalSpaceURI(partSpace) ? SpaceURI.spaceOf(partSpace) : nil
        var publicURIs: [String] = [], kept: [String] = [], dropped: [String] = []
        for uri in dedupe(order) {
            if !SpaceURI.isSpace(uri) {
                publicURIs.append(uri)
                kept.append(uri)
            } else if let space, let own = SpaceURI.spaceOf(uri), JSText.utf8Equal(own, space) {
                kept.append(uri)
            } else {
                dropped.append(uri)
            }
        }
        guard space != nil else { return MembersSplit(folderMembers: publicURIs, partMembers: nil, part: .keep, dropped: dropped) }
        let anyPrivate = kept.count > publicURIs.count
        return MembersSplit(folderMembers: publicURIs, partMembers: anyPrivate ? kept : nil,
                            part: anyPrivate ? .put : .delete, dropped: dropped)
    }

    /// `areaPartGate({ partSpace, held, read })`: may a part be written now?
    /// `held`: a part is held for the area; `read`: the personal space's were
    /// read whole this session.
    public static func areaPartGate(partSpace: String?, held: Bool = false, read: Bool = false) -> AreaPartGate {
        guard FieldPrivacy.isPersonalSpaceURI(partSpace) else { return .unavailable }
        return held || read ? .ready : .loading
    }

    /// `partsOfGoneFolders(parts, folders, { did })`: the well-formed parts
    /// whose folder a whole load no longer holds, for its sweep to delete.
    /// Never call it on a load that didn't read the folders or the parts
    /// whole.
    public static func partsOfGoneFolders(_ parts: [FolderPartRef]?, folders: [FolderRef]?,
                                          did: String? = nil) -> [FolderPartRef] {
        let have = Set((folders ?? []).map { CodeUnits($0.uri) })
        return (parts ?? []).filter { part in
            isFolderPartRow(part, did: did) && part.value["folder"]?.stringValue.map { !have.contains(CodeUnits($0)) } == true
        }
    }

    // MARK: Pieces

    /// Non-empty once trimmed.
    static func hasText(_ s: String) -> Bool { !JSText.trim(s).isEmpty }

    /// Not archived.
    static func isLive(_ t: TrackerRef) -> Bool { !jsTruthy(t.value["archivedAt"]) }

    /// Kept in a space, by its `space` or its URI.
    static func inSpace(_ t: TrackerRef) -> Bool { !(t.space ?? "").isEmpty || SpaceURI.isSpace(t.uri) }

    /// `dedupe(list)`: the first of each URI, blank ones out.
    static func dedupe(_ uris: [String]) -> [String] {
        var seen = Set<CodeUnits>()
        return uris.filter { hasText($0) && seen.insert(CodeUnits($0)).inserted }
    }

    private static func nonEmpty(_ s: String?) -> String? { s?.isEmpty == false ? s : nil }

    /// A public folder's URI, split; nil for anything else (a space's, another
    /// collection's, a malformed one).
    private static func publicFolder(_ uri: String?) -> SplitURI? {
        guard !SpaceURI.isSpace(uri), let p = Permalinks.splitAtUri(uri),
              JSText.utf8Equal(p.collection, TrackerCollection.folder.nsid) else { return nil }
        return p
    }

    /// Is `uri` a record in the personal space of `did`?
    private static func inPersonal(_ uri: String, of did: String?) -> Bool {
        guard let did, !did.isEmpty else { return false }
        return FieldPrivacy.isPersonalSpaceURI(uri, did: did)
    }

    /// Whether a part's record names this folder.
    private static func names(_ part: FolderPartRef, _ folderURI: String) -> Bool {
        part.value["folder"]?.stringValue.map { JSText.utf8Equal($0, folderURI) } ?? false
    }

    /// Whether `part` is a well-formed part of this folder's.
    private static func isPart(_ part: FolderPartRef, of folder: FolderRef?) -> Bool {
        guard let folder else { return false }
        return names(part, folder.uri) && isFolderPartRow(part)
    }

    /// A record's stored `members`, once each.
    static func memberURIs(_ members: JSONValue?) -> [String] {
        dedupe((members?.arrayValue ?? []).compactMap { $0.stringValue ?? $0.objectValue?["uri"]?.stringValue })
    }

    /// Records by URI, the last of a repeated one.
    private static func lastByURI(_ records: [RepoRecord]) -> [CodeUnits: RepoRecord] {
        Dictionary(records.map { (CodeUnits($0.uri), $0) }, uniquingKeysWith: { $1 })
    }

    private static func kind(_ t: TrackerRef) -> AreaMemberKind { t.substrate == .project ? .project : .tracker }

    private static func canJoin(uri: String?, space: String?, partSpace: String?) -> Bool {
        guard let uri, hasText(uri) else { return false }
        let named = nonEmpty(space)
        guard named != nil || SpaceURI.isSpace(uri) else { return true }
        guard FieldPrivacy.isPersonalSpaceURI(partSpace), let part = SpaceURI.spaceOf(partSpace),
              let own = named ?? SpaceURI.spaceOf(uri) else { return false }
        return JSText.utf8Equal(own, part)
    }
}
