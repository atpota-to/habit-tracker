// Areas in the store (docs/ios/port/02-store.md §1.21, §2.28, §3.4, vectors
// §5.35; `src/state/trackerStore.js#areaMembersOf`, `#createFolder`,
// `#createArea`, `#seedArea`, `#writeArea`, `#setAreaMembers`,
// `#updateFolder`, `#toggleFolderMember`, `#deleteFolder`, `#restoreArea`,
// `#dropFromAreas`; D-27): a public folder of this account's, with a page of
// its own.
//
// A public folder can't name a tracker kept in a space, so an area that holds
// some from the personal space keeps its whole order in a private part there.
// The rules are 08's `Areas`; the store only routes: the folder gets the public
// members, the part the whole order, both in one outbox write. An area with no
// private member is written exactly as a folder always was.
//
// The part on the host is written only where it can be (`areaGate`): never
// blind, since one this device hasn't read may hold another's order.

import Foundation

public extension TrackerStore {
    // MARK: What an area holds

    /// `getAreaPartsState()`: what an area's screens may assume of its private
    /// part.
    var areaPartsState: AreaPartsState {
        let space = privatePartSpace
        return AreaPartsState(partSpace: space, read: folderPartsAt != nil, reachable: space != nil || !partsUnreachable,
                              privateRead: privateTrackersRead)
    }

    /// `folderPartOf`: the part held for an area.
    func folderPart(of f: RepoRecord?) -> RepoRecord? {
        Areas.folderPartOf(folderParts, f)
    }

    /// `areaGateFor`: whether an area's part can be written now.
    func areaGate(for f: RepoRecord?) -> AreaPartGate {
        let isKnown = folderPart(of: f) != nil || f.map { areaPartsTaken[folderRkey($0)] != nil } == true
        return Areas.areaPartGate(partSpace: privatePartSpace, held: isKnown, read: folderPartsAt != nil)
    }

    /// `areaMembersOf`: an area's members, its folder's and its part's joined.
    ///
    /// - Parameter challenges: nil: the ones you made. Pass the ones you joined
    ///   too to have their records.
    func areaMembers(of f: RepoRecord?, challenges: [RepoRecord]? = nil) -> AreaMembers {
        areaMembers(of: f, Areas.Known(trackers: trackers, challenges: challenges ?? self.challenges))
    }

    /// The same of one of several, whose records are looked up once.
    internal func areaMembers(of f: RepoRecord?, _ known: Areas.Known) -> AreaMembers {
        let cur = f.flatMap { currentFolder($0.uri) } ?? f
        return Areas.areaMembers(cur, part: folderPart(of: cur), known: known, privateRead: privateTrackersRead)
    }

    /// `areasContaining`: the areas holding a tracker or a challenge; one kept
    /// in the personal space is found through its area's part.
    func areas(containing uri: String) -> [RepoRecord] {
        Areas.areasWith(uri, folders: folders, parts: folderParts)
    }

    // MARK: Making one

    /// `createFolder`: an area, in the public repo always (a group's folder is
    /// written into its space by the space actions). `members` is its whole
    /// order: one kept in the personal space goes in the part, queued with the
    /// folder. Nothing waits for the parts to be read, as no device has one
    /// under a new rkey.
    ///
    /// - Returns: nil with no account, or when the record would name a space
    ///   (said); nothing is then changed.
    @discardableResult
    func createFolder(_ fields: JSONObject = [:]) -> RepoRecord? {
        guard !noAccount else { return nil }
        let collection = TrackerCollection.folder
        let rkey = ids.tid(), at = clock.now(), now = ISOTime.string(at)
        var value: JSONObject = [
            "$type": .string(collection.nsid), "visibility": .string(TrackerVisibility.unlisted.rawValue), "members": [],
        ]
        value.merge(fields) { _, given in given }
        value["createdAt"] = .string(now)
        value["updatedAt"] = .string(now)
        var part: RepoRecord?
        let members = Self.uris(value["members"])
        if members.contains(where: { SpaceURI.isSpace($0) }) {
            let space = privatePartSpace
            let split = Areas.splitMembers(members, partSpace: space)
            value["members"] = Self.json(split.folderMembers)
            sayAreaLeftOut(split.dropped)
            if split.part == .put, let space,
               let kept = Areas.folderPartFor(folderURI: record(collection, rkey, [:]).uri, members: split.partMembers, now: at) {
                part = record(.folderPart, rkey, kept, space: space)
            }
        } else {
            value["members"] = .array(reachableMembers(value["members"], space: nil))
        }
        if refusesPublicFolder(value, rkey) { return nil }
        let folder = record(collection, rkey, value)
        folders.insert(folder, at: 0)
        if let part { folderParts = folderParts.with(part) }
        persist()
        enqueueArea(rkey, value, part: part, held: nil)
        return folder
    }

    /// `createArea`: a folder named `name`, held to the lexicon, with no icon.
    /// A member that can't be in it here (a tracker of a group's space, or a
    /// private one where no part can be written) is left out, and said.
    ///
    /// - Parameters:
    ///   - members: the whole order.
    ///   - quiet: nothing is said of the ones left out.
    @discardableResult
    func createArea(name: String?, description: String? = nil, members: [String] = [], quiet: Bool = false) -> RepoRecord? {
        guard !noAccount else { return nil }
        let space = privatePartSpace
        var kept: [String] = [], leftOut: [String] = []
        for uri in Self.uris(members) {
            let joins = !SpaceURI.isSpace(uri) || currentTracker(uri).map { Areas.canJoinArea($0, partSpace: space) }
                ?? Areas.canJoinArea(uri: uri, partSpace: space)
            if joins { kept.append(uri) } else { leftOut.append(uri) }
        }
        if !quiet { sayAreaLeftOut(leftOut) }
        let details = areaDetails(["name": .set(.string(name ?? "")), "description": .set(.string(description ?? ""))]).values
        var fields: JSONObject = ["name": details["name"] ?? "", "members": Self.json(kept)]
        fields["description"] = details["description"]
        return createFolder(fields)
    }

    /// `seedArea`: an area from a template's checklist (`Areas.templateDraft`):
    /// the trackers checked that you don't have, then the area of them and the
    /// ones you do, in the template's order. One that counts another app's
    /// records starts counting now.
    ///
    /// - Parameter system: the units new measured trackers start in; nil: the
    ///   account's.
    @discardableResult
    func seedArea(name: String?, description: String? = nil, draft: [AreaTemplateRow], system: UnitSystem? = nil) -> AreaSeedResult {
        guard !noAccount else { return AreaSeedResult(folder: nil) }
        var made: [String: String] = [:]
        var created: [RepoRecord] = []
        for item in Areas.templateSeedItems(draft, now: clock.now(), system: system ?? unitsViewer.system, cal: clock.cal) {
            // No room for the rest (D-43).
            guard let tracker = createTracker(item.substrate, fields: item.fields) else { break }
            made[item.id] = tracker.uri
            created.append(tracker)
        }
        let folder = createArea(name: name, description: description,
                                members: Areas.templateFolderMembers(draft, created: made))
        startConnections(created)
        return AreaSeedResult(folder: folder, created: created)
    }

    // MARK: Changing one

    /// `setAreaMembers`: the one write of an area's whole order: its trackers
    /// and challenges, and the trackers kept in the personal space. An edit
    /// starts from `areaMembers(of:).order`, which keeps the ones that can't be
    /// drawn here in their slots.
    ///
    /// - Returns: the private trackers it couldn't save, already said.
    @discardableResult
    func setAreaMembers(_ f: RepoRecord, _ order: [String]) -> AreaWriteResult {
        guard !noAccount else { return AreaWriteResult(ok: false) }
        let cur = currentFolder(f.uri) ?? f
        if spaceOf(cur) != nil {
            writeFolderRaw(cur, ["members": .set(Self.json(order))])
            return AreaWriteResult(ok: true)
        }
        return isArea(cur) ? writeArea(cur, order) : AreaWriteResult(ok: false)
    }

    /// `updateFolder`: `patch` over the store's own copy, written back where
    /// the folder lives. An area's name and description are held to the
    /// lexicon, and its members, when given, are its whole order. Without them
    /// its part stays as it is, unless the folder names a space (one written
    /// before the leak rule): then the edit moves that tracker to the part, or
    /// is refused and said.
    ///
    /// - Returns: what an area's private part made of its members; nil for a
    ///   folder written as it is.
    @discardableResult
    func updateFolder(_ f: RepoRecord, _ patch: RecordPatch) -> AreaWriteResult? {
        guard !noAccount else { return nil }
        let cur = currentFolder(f.uri) ?? f
        guard isArea(cur) else {
            writeFolderRaw(cur, patch)
            return nil
        }
        var details = areaDetails(patch)
        details["members"] = nil
        if patch.touches("members") {
            let members = patch.values["members"]
            guard isPlainArea(cur), !Self.namesSpace(members?.arrayValue ?? []) else {
                return writeArea(cur, Self.uris(members), details)
            }
            details.setJSON("members", members)
        } else if Self.namesSpace(self.members(of: cur)) {
            return writeArea(cur, editableOrder(cur), details)
        }
        writeFolderRaw(cur, details)
        return nil
    }

    /// `toggleFolderMember`: takes a tracker or a challenge out of the folder,
    /// or puts it in, last. What the part holds stays where it is.
    @discardableResult
    func toggleFolderMember(_ f: RepoRecord, memberUri: String) -> AreaWriteResult? {
        guard !noAccount else { return AreaWriteResult(ok: false) }
        let cur = currentFolder(f.uri) ?? f
        if isArea(cur), !isPlainArea(cur) || SpaceURI.isSpace(memberUri) {
            let order = editableOrder(cur), rest = order.without(memberUri)
            return setAreaMembers(cur, rest.count < order.count ? rest : order + [memberUri])
        }
        let next = lists(cur, memberUri) ? members(of: cur, without: memberUri) : members(of: cur) + [.string(memberUri)]
        return updateFolder(cur, ["members": .set(.array(next))])
    }

    // MARK: Deleting one

    /// `deleteFolder`: the folder, never what is in it, and an area's private
    /// part where one may be written: the one held, else blind, for one made
    /// since on another device. Elsewhere, and where this device deleted it
    /// already (`areaPartsTaken`), none is deleted: before the parts are read
    /// an Undo couldn't put back one it hasn't seen. A later load that reads
    /// them deletes it, its folder gone.
    ///
    /// - Returns: what an area's Undo puts back; nil for a folder that isn't
    ///   one, or with no account.
    @discardableResult
    func deleteFolder(_ f: RepoRecord) -> AreaDeletion? {
        guard !noAccount else { return nil }
        let cur = currentFolder(f.uri) ?? f
        let rkey = folderRkey(cur)
        guard isArea(cur) else {
            folders.removeAll { $0.uri == cur.uri }
            persist()
            enqueueDelete(.folder, rkey, space: spaceOf(cur))
            return nil
        }
        let held = folderPart(of: cur)
        let isWritten = areaGate(for: cur) == .ready && (held != nil || folderPartsAt != nil)
        let space = isWritten ? held?.spaceURI ?? privatePartSpace : nil
        if space == nil { areasDeletedHere.insert(rkey) }
        folders.removeAll { $0.uri == cur.uri }
        if let held { folderParts = folderParts.without(held) }
        persist()
        var items = [BatchItem(type: .delete, collection: TrackerCollection.folder.nsid, rkey: rkey)]
        if let space { items.append(partItem(.delete, of: .folderPart, rkey, nil, space: space, held: held?.value)) }
        enqueueBatch(items)
        return AreaDeletion(folder: cur, part: held)
    }

    /// `restoreArea`: undoes `deleteFolder`: the folder at its own rkey, and its
    /// part where one was held and can be written. A delete still queued
    /// becomes the put. Where no part can be written, none was deleted: the
    /// copy held here comes back as it was, never queued.
    ///
    /// - Returns: the folder; nil when it can't come back.
    @discardableResult
    func restoreArea(_ deletion: AreaDeletion) -> RepoRecord? {
        var folder = deletion.folder
        guard !noAccount, isArea(folder) else { return nil }
        let rkey = folderRkey(folder), now = clock.now()
        // One from before the leak rule never comes back naming a space.
        folder.value["members"] = .array(members(of: folder).filter { $0.stringValue.map { !SpaceURI.isSpace($0) } ?? false })
        folder.value["$type"] = .string(TrackerCollection.folder.nsid)
        folder.value["updatedAt"] = .string(ISOTime.string(now))
        folder.rkey = rkey
        var part: RepoRecord?
        var copy: RepoRecord?
        if let held = deletion.part {
            if let space = privatePartSpace {
                // The space its delete was queued in, so the put replaces it.
                let own = spaceOf(held).flatMap { FieldPrivacy.isPersonalSpaceURI($0, did: did) ? $0 : nil } ?? space
                part = Areas.folderPartFor(folderURI: folder.uri, members: Areas.memberURIs(held.value["members"]), now: now, prior: held.value)
                    .map { record(.folderPart, rkey, $0, space: own) }
            } else {
                copy = Areas.folderPartOf([held], folder).map { asHeld($0, $0.value) }
            }
        }
        if refusesPublicFolder(folder.value, rkey) { return nil }
        folders = [folder] + folders.filter { $0.uri != folder.uri }
        if let back = part ?? copy { folderParts = folderParts.with(back) }
        persist()
        enqueueArea(rkey, folder.value, part: part, held: nil)
        return folder
    }
}

extension TrackerStore {
    /// Is this folder an area: a public one of this account's? One kept in a
    /// space, a group's name, never is.
    func isArea(_ folder: RepoRecord) -> Bool {
        guard let did, spaceOf(folder) == nil else { return false }
        return Areas.isAreaFolder(folder, did: did)
    }

    /// `dropFromAreas`: takes a tracker or a challenge out of every area that
    /// holds it, its part's too.
    func dropFromAreas(_ uri: String) {
        for folder in areas(containing: uri) {
            if isPlainArea(folder) {
                writeFolderRaw(folder, ["members": .set(.array(members(of: folder, without: uri)))])
            } else {
                setAreaMembers(folder, editableOrder(folder).without(uri))
            }
        }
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
}

private extension TrackerStore {
    /// `privateTrackersRead`: the personal space's trackers were read whole
    /// this session, so one it doesn't hold is gone, not unread. Where spaces
    /// work and there is no personal one, there is none to read.
    var privateTrackersRead: Bool {
        if let space = privatePartSpace { return spaceTrackerReads[space]?.isSuperset(of: SpaceMerge.trackerCollections) == true }
        return folderPartsAt != nil && spaces.status == .ready && partsUnreachable
    }

    /// `isPlainArea`: no part held, and no space named: the store edits its
    /// members as the record lists them, so that one it doesn't hold keeps its
    /// place.
    func isPlainArea(_ folder: RepoRecord) -> Bool {
        folderPart(of: folder) == nil && !Self.namesSpace(members(of: folder))
    }

    /// `editableOrder`: what an edit starts from. Before a whole load this
    /// session a member the store doesn't hold may only be unread, so nothing
    /// is dropped.
    func editableOrder(_ folder: RepoRecord) -> [String] {
        loadedAt == nil ? Areas.joinedOrder(folder, part: folderPart(of: folder)) : areaMembers(of: folder).order
    }

    /// `writeArea`: an area's whole order, split. The folder is written when
    /// its public members changed or `details` says something, the part when
    /// its order did and it can be written; the part goes when no member is
    /// private any more. Where no part can be written the host's stays, and the
    /// copy held here follows the edit.
    ///
    /// A private tracker added while the part can't be written is left out and
    /// said. One the folder itself names, from before the leak rule, would have
    /// nowhere to be kept: that edit is refused whole.
    func writeArea(_ cur: RepoRecord, _ order: [String], _ details: RecordPatch = [:]) -> AreaWriteResult {
        let rkey = folderRkey(cur), space = privatePartSpace
        let held = folderPart(of: cur), gate = areaGate(for: cur)
        let heldOrder = Self.uris(held?.value["members"])
        var order = Self.uris(order)
        var refused: [String] = []
        if let hold = gate.hold {
            let asked = Set(order.map(CodeUnits.init)), inPart = Set(heldOrder.map(CodeUnits.init))
            let stranded = members(of: cur).compactMap(\.stringValue).filter {
                isPrivate($0) && asked.contains(CodeUnits($0)) && !inPart.contains(CodeUnits($0))
            }
            if !stranded.isEmpty {
                sayUnsaved(stranded, hold)
                return AreaWriteResult(ok: false, refused: stranded)
            }
            let before = Set(editableOrder(cur).map(CodeUnits.init))
            refused = order.filter { isPrivate($0) && !before.contains(CodeUnits($0)) }
            if !refused.isEmpty {
                let out = Set(refused.map(CodeUnits.init))
                order.removeAll { out.contains(CodeUnits($0)) }
            }
        }
        let split = Areas.splitMembers(order, partSpace: space)
        var folder: JSONObject?
        if !details.isEmpty || members(of: cur) != split.folderMembers.map(JSONValue.string) {
            var value = details.applied(to: cur.value)
            value["members"] = Self.json(split.folderMembers)
            value["$type"] = .string(TrackerCollection.folder.nsid)
            value["updatedAt"] = .string(nowIso)
            if refusesPublicFolder(value, rkey) { return AreaWriteResult(ok: false) }
            folder = value
        }
        var put: RepoRecord?
        var dropped: RepoRecord?
        var copy: RepoRecord?
        switch split.part {
        case .put where gate == .ready:
            // A refusal let go of the part the host may have, so this edit says
            // it again whether or not it changed.
            let decidedAway = partsDecidedAway.remove("\(TrackerCollection.folderPart.nsid)::\(rkey)") != nil
            if decidedAway || held == nil || !Self.same(heldOrder, split.partMembers ?? []) {
                put = Areas.folderPartFor(folderURI: cur.uri, members: split.partMembers, now: clock.now(),
                                           prior: (held ?? areaPartsTaken[rkey])?.value)
                    .map { record(.folderPart, rkey, $0, space: space, cid: held?.cid) }
            }
        case .delete:
            dropped = held
        case .keep:
            let kept = order.filter { !SpaceURI.isSpace($0) || isPrivate($0) }
            if let held, kept.contains(where: isPrivate), !Self.same(heldOrder, kept) {
                var value = held.value
                value["members"] = Self.json(kept)
                copy = asHeld(held, value)
            }
        default: break
        }
        if let folder { replaceFolder(cur.uri, folder) }
        if let part = put ?? copy { folderParts = folderParts.with(part) } else if let dropped { folderParts = folderParts.without(dropped) }
        if put != nil { areaPartsTaken[rkey] = nil } else if let dropped { areaPartsTaken[rkey] = dropped }
        if folder != nil || put != nil || copy != nil || dropped != nil { persist() }
        sayAreaLeftOut(split.dropped.filter { !isPrivate($0) })
        if !refused.isEmpty { sayUnsaved(refused, gate.hold ?? .unavailable) }
        enqueueArea(rkey, folder, part: put, held: held?.value, dropping: dropped)
        return AreaWriteResult(ok: true, refused: refused)
    }

    /// An area's folder and its part, in one outbox write, the part after the
    /// folder.
    ///
    /// - Parameter held: the part as the store held it before, which is the
    ///   host's.
    func enqueueArea(_ rkey: String, _ folder: JSONObject?, part: RepoRecord?, held: JSONObject?, dropping dropped: RepoRecord? = nil) {
        var items: [BatchItem] = []
        if let folder { items.append(BatchItem(type: .put, collection: TrackerCollection.folder.nsid, rkey: rkey, record: folder)) }
        if let part {
            items.append(partItem(.put, of: .folderPart, rkey, part.value, space: part.spaceURI, held: held))
        } else if let dropped {
            items.append(partItem(.delete, of: .folderPart, rkey, nil, space: dropped.spaceURI, held: held))
        }
        enqueueBatch(items)
    }

    /// A copy of a part held here, never queued: its rkey and space its own,
    /// its stamps kept.
    func asHeld(_ part: RepoRecord, _ value: JSONObject) -> RepoRecord {
        var copy = part
        copy.rkey = PartBackstop.rkey(of: part) ?? ""
        copy.space = part.spaceURI
        copy.value = value
        return copy
    }

    // MARK: What is said

    /// `sayAreaLeftOut`: the members no record of an area may name here, said
    /// once each for a group's and for the personal space's.
    func sayAreaLeftOut(_ uris: [String]) {
        if uris.contains(where: { !isPrivate($0) }) { toasts.push(LeakRefusal.folder.message, .error) }
        let personal = uris.filter(isPrivate)
        if !personal.isEmpty { sayUnsaved(personal, .unavailable) }
    }

    func sayUnsaved(_ uris: [String], _ hold: PartsHold) {
        toasts.push(Areas.privateUnsavedWords(uris.map { Analytics.truthyString(currentTracker($0)?.value["name"]) }, hold), .error)
    }

    // MARK: Lists of members

    /// `inPersonalSpace`: kept in this account's personal space.
    func isPrivate(_ uri: String) -> Bool {
        did != nil && FieldPrivacy.isPersonalSpaceURI(uri, did: did)
    }

    static func namesSpace(_ members: [JSONValue]) -> Bool {
        members.contains { $0.stringValue.map { SpaceURI.isSpace($0) } ?? false }
    }

    /// `uriList`: the texts of a list, once each, empty ones out.
    static func uris(_ members: JSONValue?) -> [String] {
        uris(members?.arrayValue?.compactMap(\.stringValue) ?? [])
    }

    static func uris(_ members: [String]) -> [String] {
        var seen: Set<CodeUnits> = []
        return members.filter { !$0.isEmpty && seen.insert(CodeUnits($0)).inserted }
    }

    static func json(_ uris: [String]) -> JSONValue {
        .array(uris.map(JSONValue.string))
    }

    /// `sameList`.
    static func same(_ a: [String], _ b: [String]) -> Bool {
        a.elementsEqual(b, by: JSText.utf8Equal)
    }
}

private extension [String] {
    func without(_ uri: String) -> [String] {
        filter { !JSText.utf8Equal($0, uri) }
    }
}

private extension [RepoRecord] {
    func without(_ part: RepoRecord) -> [RepoRecord] {
        without(PartBackstop.rkey(of: part) ?? "", in: part.spaceURI)
    }
}
