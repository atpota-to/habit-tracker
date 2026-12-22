// Folders written (docs/ios/port/02-store.md §1.12, §2.10, §2.28, §3.4;
// `src/state/trackerStore.js#createFolder`, `#updateFolder`, `#writeFolderRaw`,
// `#toggleFolderMember`, `#deleteFolder`, `#dropFromAreas`): a name over an
// ordered list of trackers and challenges, each by its URI. Yours in the public
// repo are areas on screen (D-27); one kept in a space names its group.
//
// A folder may list only what its own repo can name (`LeakRule`): a public one
// never lists a tracker kept in a space.

import Foundation

public extension TrackerStore {
    /// `createFolder`: an area, in the public repo always (a group's folder is
    /// written into its space by the space actions).
    ///
    /// - Returns: nil with no account, or when the record would name a space
    ///   (said); nothing is then changed.
    @discardableResult
    func createFolder(_ fields: JSONObject = [:]) -> RepoRecord? {
        guard !noAccount else { return nil }
        let collection = TrackerCollection.folder
        let rkey = ids.tid(), now = nowIso
        var value: JSONObject = [
            "$type": .string(collection.nsid), "visibility": .string(TrackerVisibility.unlisted.rawValue), "members": [],
        ]
        value.merge(fields) { _, given in given }
        value["createdAt"] = .string(now)
        value["updatedAt"] = .string(now)
        value["members"] = .array(reachableMembers(value["members"], space: nil))
        if refusesPublicFolder(value, rkey) { return nil }
        let folder = record(collection, rkey, value)
        folders.insert(folder, at: 0)
        persist()
        enqueuePut(collection, rkey, value)
        return folder
    }

    /// `updateFolder`: `patch` over the store's own copy, written back where
    /// the folder lives. An area's name and description are held to the
    /// lexicon.
    ///
    /// - Returns: what an area's private part made of its members; nil for a
    ///   folder written as it is.
    @discardableResult
    func updateFolder(_ f: RepoRecord, _ patch: RecordPatch) -> AreaWriteResult? {
        guard !noAccount else { return nil }
        let cur = currentFolder(f.uri) ?? f
        writeFolderRaw(cur, isArea(cur) ? areaDetails(patch) : patch)
        return nil
    }

    /// `toggleFolderMember`: takes a tracker or a challenge out of the folder,
    /// or puts it in, last.
    @discardableResult
    func toggleFolderMember(_ f: RepoRecord, memberUri: String) -> AreaWriteResult? {
        guard !noAccount else { return AreaWriteResult(ok: false) }
        let cur = currentFolder(f.uri) ?? f
        let next = lists(cur, memberUri) ? members(of: cur, without: memberUri) : members(of: cur) + [.string(memberUri)]
        return updateFolder(cur, ["members": .set(.array(next))])
    }

    /// `deleteFolder`: the folder, never what is in it.
    ///
    /// - Returns: what an area's Undo puts back; nil for a folder that isn't
    ///   one, or with no account.
    @discardableResult
    func deleteFolder(_ f: RepoRecord) -> AreaDeletion? {
        guard !noAccount else { return nil }
        let cur = currentFolder(f.uri) ?? f
        folders.removeAll { $0.uri == cur.uri }
        persist()
        enqueueDelete(.folder, folderRkey(cur), space: spaceOf(cur))
        return isArea(cur) ? AreaDeletion(folder: cur) : nil
    }
}

extension TrackerStore {
    /// `currentFolder`: the store's own copy, whatever a caller holds.
    func currentFolder(_ uri: String) -> RepoRecord? {
        folders.first { $0.uri == uri }
    }

    /// Is this folder an area: a public one of this account's? One kept in a
    /// space, a group's name, never is.
    func isArea(_ folder: RepoRecord) -> Bool {
        guard let did, spaceOf(folder) == nil else { return false }
        return JSText.utf8Equal(folder.uri, buildAtUri(did: did, collection: TrackerCollection.folder.nsid, rkey: folderRkey(folder)))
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
        if let i = folders.firstIndex(where: { $0.uri == cur.uri }) { folders[i].value = value }
        persist()
        enqueuePut(collection, folderRkey(cur), value, space: space)
    }

    /// `refusesPublicFolder`: the backstop at enqueue, asked before anything
    /// changes, so a refused write leaves the store as it was.
    func refusesPublicFolder(_ record: JSONObject, _ rkey: String) -> Bool {
        refusePrivateLeak(TrackerCollection.folder.nsid, record, space: nil, dest: nil, rkey: rkey, prior: nil, priorRoute: nil)
    }

    /// `areaDetails`: an area's name and description as the lexicon takes them,
    /// trimmed. A name that comes to nothing keeps the one it has; a
    /// description that does is taken off.
    func areaDetails(_ patch: RecordPatch) -> RecordPatch {
        func held(_ key: String, _ graphemes: Int, _ bytes: Int) -> String {
            guard case .set(.string(let text))? = patch[key] else { return "" }
            return JSText.trim(JSText.clampText(JSText.trim(text), graphemes: graphemes, bytes: bytes))
        }
        var out = patch
        if patch.touches("name") {
            let name = held("name", StoreLimits.areaName, StoreLimits.areaNameBytes)
            out["name"] = name.isEmpty ? nil : .set(.string(name))
        }
        if patch.touches("description") {
            let text = held("description", StoreLimits.areaDescription, StoreLimits.areaDescriptionBytes)
            out["description"] = text.isEmpty ? .remove : .set(.string(text))
        }
        return out
    }

    /// `dropFromAreas`: takes a tracker or a challenge out of every area that
    /// lists it.
    func dropFromAreas(_ uri: String) {
        for folder in folders where isArea(folder) && lists(folder, uri) {
            writeFolderRaw(folder, ["members": .set(.array(members(of: folder, without: uri)))])
        }
    }
}
