// What a group's space is called (docs/ios/port/13-screens-social-you.md §6.2).
// A circle keeps its name in its space. An Atmosphere Group's tracker space
// holds none: the group says it for itself, so it is asked there.
//
//     cx.spaces.groupName(uri, cx.groups)      // "" while nobody has said
//     cx.groups.kind(ofSpace: uri)             // .group, .circle, nil in none

import Foundation

extension AtGroupStore {
    /// The Atmosphere Group whose space this is; nil for a circle's, and
    /// for a group the app hasn't come across.
    public func group(ofSpace uri: String?) -> String? {
        AtGroups.groupDid(ofSpace: uri).flatMap { isKnown($0) ? $0 : nil }
    }

    /// Which of the two a shared space is; nil for a record in none.
    public func kind(ofSpace uri: String?) -> GroupKind? {
        guard let uri, SpaceURI.isSpace(uri) else { return nil }
        return group(ofSpace: uri) == nil ? .circle : .group
    }

    /// A group can be started here besides a circle, by what the session said
    /// (the server names a group host), so nothing is asked for it.
    public var canStart: Bool { status != .off && status != .idle && host != .absent }

    /// The Atmosphere Group a page's address names, by its DID, its space or a
    /// handle: one this session looked up, or one of yours. nil: nobody has
    /// asked yet, or it is a circle's space.
    public func did(named ref: String) -> String? {
        if SpaceURI.isSpace(ref) { return group(ofSpace: ref) }
        let typed = JSText.trim(ref), name = AtGroups.isDID(typed) ? typed : AtGroups.cleanRef(typed)
        if AtGroups.isDID(name) { return name }
        return handles[name] ?? mine.first { groups[$0]?.handle == name }
    }
}

extension SpaceStore {
    /// A group's name, whichever kind it is: "" until it is read, and for one
    /// with none.
    public func groupName(_ uri: String, _ groups: AtGroupStore) -> String {
        guard let did = groups.group(ofSpace: uri) else { return (labelsBySpace[uri] ?? nil) ?? "" }
        guard let entry = groups.groups[did], entry.handle != nil || entry.profile?.about?.displayName.isEmpty == false else { return "" }
        return AtGroups.name(entry.profile, handle: entry.handle)
    }
}
