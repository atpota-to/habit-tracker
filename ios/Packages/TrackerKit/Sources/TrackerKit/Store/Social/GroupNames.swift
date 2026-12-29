// What a group's space is called (docs/ios/port/13-screens-social-you.md §6.2).
// A private group keeps its name in its space. An Atmosphere Group's tracker
// space holds none: the group says it for itself, so it is asked there.
//
//     cx.spaces.groupName(uri, cx.groups)      // "" while nobody has said

import Foundation

extension AtGroupStore {
    /// The Atmosphere Group whose space this is; nil for a private group's, and
    /// for a group the app hasn't come across.
    public func group(ofSpace uri: String?) -> String? {
        AtGroups.groupDid(ofSpace: uri).flatMap { isKnown($0) ? $0 : nil }
    }

    /// The Atmosphere Group a page's address names, by its DID, its space or a
    /// handle: one this session looked up, or one of yours. nil: nobody has
    /// asked yet, or it is a private group's space.
    public func did(named ref: String) -> String? {
        if SpaceURI.isSpace(ref) { return group(ofSpace: ref) }
        let typed = JSText.trim(ref), name = AtGroups.isDID(typed) ? typed : AtGroups.cleanRef(typed)
        if AtGroups.isDID(name) { return name }
        return handles[name] ?? mine.first { groups[$0]?.handle == name }
    }
}

extension SpaceStore {
    /// A group's name, whichever kind it is: "" until it is read, and for one
    /// with none. The web names only private groups (C-294).
    public func groupName(_ uri: String, _ groups: AtGroupStore) -> String {
        guard let did = groups.group(ofSpace: uri) else { return (labelsBySpace[uri] ?? nil) ?? "" }
        guard let entry = groups.groups[did], entry.handle != nil || entry.profile?.about?.displayName.isEmpty == false else { return "" }
        return AtGroups.name(entry.profile, handle: entry.handle)
    }
}
