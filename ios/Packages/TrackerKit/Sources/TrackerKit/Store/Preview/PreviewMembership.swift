// `-spaces member` (docs/ios/README.md A4.3): the sample account in someone
// else's private group. The web's harness has only the group the account made
// itself, so this is that one made by the first of its members instead: it is
// under their account, and its name and its challenge are in their repo. The
// account has what a member has there, its own tracker, its place in the
// challenge and its entries.

#if DEBUG
import Foundation

struct PreviewMembership {
    /// The group as the fixtures have it.
    let group: ParsedSpaceURI
    /// Whose it is here.
    let maker: String

    /// What the one who made a group keeps there for everyone.
    private static let makers = [TrackerCollection.folder.nsid, TrackerCollection.challenge.nsid]

    /// nil: the account made none, or there is nobody else in it.
    init?(spaces: [PreviewHost.Space], members: [PreviewPerson]) {
        guard let group = spaces.first(where: { $0.type == SpaceType.group.nsid }).flatMap({ SpaceURI.parse($0.uri) }),
              let maker = members.first?.did else { return nil }
        (self.group, self.maker) = (group, maker)
    }

    func moved(_ space: PreviewHost.Space, publishesMembers: Bool) -> PreviewHost.Space {
        guard space.uri == group.spaceUri else { return space }
        return PreviewHost.Space(uri: address(space.uri), type: space.type, skey: space.skey,
                                 policy: SpacePolicy.member(publishMembers: publishesMembers))
    }

    func moved(_ row: PreviewRow) -> PreviewRow {
        guard row.space == group.spaceUri else { return row }
        var out = row
        out.space = address(group.spaceUri)
        out.did = holder(of: row.collection, row.did)
        out.value = row.value.mapValues(moved)
        if row.collection == TrackerCollection.challenge.nsid {
            // Asked in by the maker: everyone but them.
            let asked = (row.value["allowlist"]?.arrayValue ?? []).compactMap(\.stringValue)
            out.value["allowlist"] = .array(([group.authority] + asked.filter { $0 != maker }).map(JSONValue.string))
        }
        // A day's entry has a key made of its tracker's address.
        if let tracker = row.value["tracker"]?.stringValue, let date = row.value["date"]?.stringValue,
           row.rkey == deterministicEntryRkey(trackerUri: tracker, date: date) {
            out.rkey = deterministicEntryRkey(trackerUri: address(tracker), date: date)
        }
        return out
    }

    /// Where the group, or a record in it, is here.
    func address(_ uri: String) -> String {
        guard let at = SpaceURI.parse(uri), at.spaceUri == group.spaceUri,
              let theirs = SpaceURI.build(authority: maker, type: at.type, skey: at.skey) else { return uri }
        guard let did = at.did, let collection = at.collection, let rkey = at.rkey else { return theirs }
        return "\(theirs)/\(holder(of: collection, did))/\(collection)/\(rkey)"
    }

    private func holder(of collection: String, _ did: String) -> String {
        did == group.authority && Self.makers.contains(collection) ? maker : did
    }

    private func moved(_ value: JSONValue) -> JSONValue {
        switch value {
        case .string(let text): .string(SpaceURI.isSpace(text) ? address(text) : text)
        case .array(let items): .array(items.map(moved))
        case .object(let held): .object(held.mapValues(moved))
        default: value
        }
    }
}
#endif
