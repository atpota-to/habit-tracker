import Foundation

// utils/folders.js (05 §2.24): editing a folder's members. A folder stores
// its members as ordered URIs, trackers and challenges alike. The editor
// only draws the ones it can show (live trackers in the folder's own repo),
// so a reorder moves those and leaves every other member (an archived
// tracker, a challenge) in the slot it had.

public enum FolderMembers {
    /// isChallengeUri: is this member URI a challenge's, public or in a space?
    public static func isChallengeUri(_ uri: String?) -> Bool {
        collection(of: uri).map { JSText.utf8Equal($0, TrackerCollection.challenge.nsid) } ?? false
    }

    /// seedMembers: the members an editor starts from. The folder's own
    /// order, keeping the trackers the store holds (archived ones too, so
    /// their slot survives) and every challenge, and dropping the URIs of
    /// trackers that no longer exist.
    public static func seedMembers(_ folder: FolderRef?, _ trackers: [TrackerRef]) -> [String] {
        let known = Set(trackers.map { OrderedJSON.ExactKey($0.uri) })
        return (folder?.value["members"]?.arrayValue ?? []).compactMap { member in
            guard let uri = member.stringValue, known.contains(OrderedJSON.ExactKey(uri)) || isChallengeUri(uri) else { return nil }
            return uri
        }
    }

    /// folderCandidates: the trackers a folder can hold and draw. The live
    /// ones in the folder's own repo: a public folder never lists a tracker
    /// that is in a space. No folder (a new one) means the public repo.
    public static func folderCandidates(_ trackers: [TrackerRef], folder: FolderRef? = nil) -> [TrackerRef] {
        trackers.filter { !$0.tracker.isArchived && SpaceURI.sameRepo($0.spaceURI, folder?.spaceURI) }
    }

    /// shownMembers: the members the editor draws, in member order: the
    /// candidates that are members.
    public static func shownMembers(_ members: [String], _ candidates: [TrackerRef]) -> [TrackerRef] {
        members.compactMap { uri in candidates.first { JSText.utf8Equal($0.uri, uri) } }
    }

    /// outsideMembers: the candidates not in the folder yet, in store order.
    public static func outsideMembers(_ members: [String], _ candidates: [TrackerRef]) -> [TrackerRef] {
        let held = Set(members.map(OrderedJSON.ExactKey.init))
        return candidates.filter { !held.contains(OrderedJSON.ExactKey($0.uri)) }
    }

    /// setMember: a member added at the end (`into`), or taken out. The
    /// same list when it is already in.
    public static func setMember(_ members: [String], _ uri: String, into: Bool) -> [String] {
        if into { return members.contains { JSText.utf8Equal($0, uri) } ? members : members + [uri] }
        return members.filter { !JSText.utf8Equal($0, uri) }
    }

    /// moveMember: a drawn member moved from place `from` to place `to`
    /// among the drawn ones (the places `shownMembers` gives). The members
    /// that are not drawn keep their slots. The same list for equal places
    /// or one out of range.
    public static func moveMember(_ members: [String], from: Int, to: Int, isShown: (String) -> Bool) -> [String] {
        var order = members.filter(isShown)
        guard from != to, order.indices.contains(from), order.indices.contains(to) else { return members }
        order.insert(order.remove(at: from), at: to)
        var next = order.makeIterator()
        // `order[k++]`: one drawn member for each drawn slot, in order.
        return members.map { isShown($0) ? (next.next() ?? $0) : $0 }
    }

    /// collectionOf: the collection a record URI names, in either form.
    private static func collection(of uri: String?) -> String? {
        guard SpaceURI.isSpace(uri) else { return collectionOfPublicUri(uri) }
        return SpaceURI.parse(uri)?.collection.flatMap { $0.isEmpty ? nil : $0 }
    }
}
