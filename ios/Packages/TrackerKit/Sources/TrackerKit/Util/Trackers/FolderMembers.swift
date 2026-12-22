// Editing a folder's members (docs/ios/port/05-utils-trackers.md §2.24;
// `src/utils/folders.js`; vectors §5.17 "trackers and folders").
//
// A folder lists trackers and challenges as ordered URIs. An editor draws
// only the live trackers in the folder's own repo, so a move among those
// leaves every other member (an archived tracker, a challenge) in the place
// it had.

import Foundation

public enum FolderMembers {
    /// `isChallengeUri(uri)`: a challenge's record URI, public or in a space.
    public static func isChallengeUri(_ uri: String?) -> Bool {
        let collection = SpaceURI.isSpace(uri) ? SpaceURI.parse(uri)?.collection : collectionOfPublicUri(uri)
        return collection == TrackerCollection.challenge.nsid
    }

    /// `seedMembers(folder, trackers)`: what an editor starts from: the
    /// folder's order, with the trackers the store holds (archived ones keep
    /// their place) and every challenge, and without a tracker that is gone.
    public static func seedMembers(_ folder: FolderRef?, _ trackers: [TrackerRef]) -> [String] {
        let known = Set(trackers.map(\.uri))
        return (folder?.folder.members ?? []).filter { known.contains($0) || isChallengeUri($0) }
    }

    /// `folderCandidates(trackers, folder)`: the trackers a folder can hold
    /// and draw: live, and in its own repo, since a public folder naming a
    /// space's tracker would publish that space. nil is a new folder, in the
    /// public repo.
    public static func folderCandidates(_ trackers: [TrackerRef], _ folder: FolderRef? = nil) -> [TrackerRef] {
        trackers.filter { !$0.tracker.isArchived && SpaceURI.sameRepo($0.space, folder?.space) }
    }

    /// `shownMembers(members, candidates)`: the members an editor draws, in
    /// order.
    public static func shownMembers(_ members: [String], _ candidates: [TrackerRef]) -> [TrackerRef] {
        let byUri = Dictionary(candidates.map { ($0.uri, $0) }, uniquingKeysWith: { first, _ in first })
        return members.compactMap { byUri[$0] }
    }

    /// `outsideMembers(members, candidates)`: the candidates not in it yet,
    /// in the store's order.
    public static func outsideMembers(_ members: [String], _ candidates: [TrackerRef]) -> [TrackerRef] {
        let set = Set(members)
        return candidates.filter { !set.contains($0.uri) }
    }

    /// `setMember(members, uri, into)`: put in at the end, or taken out;
    /// unchanged when it already is.
    public static func setMember(_ members: [String], _ uri: String, into: Bool) -> [String] {
        if into { return members.contains(uri) ? members : members + [uri] }
        return members.filter { $0 != uri }
    }

    /// `moveMember(members, from, to, isShown)`: `from` and `to` are places
    /// among the members drawn; the rest keep theirs. Unchanged for a move
    /// out of range.
    public static func moveMember(_ members: [String], from: Int, to: Int, isShown: (String) -> Bool) -> [String] {
        let places = members.indices.filter { isShown(members[$0]) }
        guard from != to, places.indices.contains(from), places.indices.contains(to) else { return members }
        var order = places.map { members[$0] }
        order.insert(order.remove(at: from), at: to)
        var out = members
        for (place, uri) in zip(places, order) { out[place] = uri }
        return out
    }
}
