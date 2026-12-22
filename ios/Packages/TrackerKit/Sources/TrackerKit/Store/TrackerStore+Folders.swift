// A folder's record written as it is (docs/ios/port/02-store.md §1.12, §1.21,
// §2.28; `src/state/trackerStore.js#writeFolderRaw`, `#reachableMembers`,
// `#currentFolder`): a name over an ordered list of trackers and challenges,
// each by its URI. Yours in the public repo are areas on screen
// (`TrackerStore+Areas`); one kept in a space names its group, and is written
// only this way.
//
// A folder may list only what its own repo can name (`LeakRule`): a public one
// never lists a tracker kept in a space.

import Foundation

extension TrackerStore {
    /// `currentFolder`: the store's own copy, whatever a caller holds.
    func currentFolder(_ uri: String) -> RepoRecord? {
        folders.first { $0.uri == uri }
    }

    func folderRkey(_ folder: RepoRecord) -> String {
        folder.rkey.isEmpty ? SpaceURI.rkeyOf(folder.uri) ?? "" : folder.rkey
    }

    /// `rawMembersOf`: what the record lists, as it lists it.
    func members(of folder: RepoRecord) -> [JSONValue] {
        folder.value["members"]?.arrayValue ?? []
    }

    func members(of folder: RepoRecord, without uri: String) -> [JSONValue] {
        members(of: folder).filter { $0 != .string(uri) }
    }

    func lists(_ folder: RepoRecord, _ uri: String) -> Bool {
        members(of: folder).contains(.string(uri))
    }

    /// `reachableMembers`: the ones a folder kept in `space` can name. It says
    /// so when it leaves one out; the screens offer none that it would.
    func reachableMembers(_ members: JSONValue?, space: String?) -> [JSONValue] {
        let given = members?.arrayValue ?? []
        let kept = given.filter { member in
            member.stringValue.map { LeakRule.canReference(dest: space, uri: $0) } == true
        }
        if kept.count < given.count { toasts.push(LeakRefusal.folder.message, .error) }
        return kept
    }

    /// `writeFolderRaw`: the folder with `patch` over it, in its own repo. The
    /// record names no parent, so its own URI has to say which: a group's name
    /// written to the public repo would publish the name, and every tracker in
    /// the space that it lists.
    func writeFolderRaw(_ cur: RepoRecord, _ patch: RecordPatch) {
        let collection = TrackerCollection.folder
        let space = spaceOf(cur)
        var value = patch.applied(to: cur.value)
        value["$type"] = .string(collection.nsid)
        value["updatedAt"] = .string(nowIso)
        if patch.touches("members") { value["members"] = .array(reachableMembers(value["members"], space: space)) }
        if space == nil, refusesPublicFolder(value, folderRkey(cur)) { return }
        replaceFolder(cur.uri, value)
        persist()
        enqueuePut(collection, folderRkey(cur), value, space: space)
    }

    func replaceFolder(_ uri: String, _ value: JSONObject) {
        if let i = folders.firstIndex(where: { $0.uri == uri }) { folders[i].value = value }
    }

    /// `refusesPublicFolder`: the backstop at enqueue, asked before anything
    /// changes, so a refused write leaves the store as it was.
    func refusesPublicFolder(_ record: JSONObject, _ rkey: String) -> Bool {
        refusePrivateLeak(TrackerCollection.folder.nsid, record, space: nil, dest: nil, rkey: rkey, prior: nil, priorRoute: nil)
    }
}
