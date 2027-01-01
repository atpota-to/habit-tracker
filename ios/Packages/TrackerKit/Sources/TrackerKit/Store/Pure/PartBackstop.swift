// The rules that keep a private value out of the public repo at the moment it
// is queued (docs/ios/port/02-store.md §1.20, §2.26, §3.1; `src/state/
// trackerStore.js#isFolderPartRecordFor`, `#carriesPrivateValue`,
// `#unsavedPrivateWords`, `#unsavedPrivateKeys`, `#partsOfGoneTrackers`), over
// 08's `FieldPrivacy`. Pure: the store passes the account and the tracker.

import Foundation

enum PartBackstop {
    /// `PARENT_OF_PART`: the public record a private part rides with, for a
    /// part's collection.
    static func parent(of collection: String) -> TrackerCollection? {
        switch TrackerCollection(nsid: collection) {
        case .entryPart?: .entry
        case .folderPart?: .folder
        default: nil
        }
    }

    /// The part that rides with a write to the public repo, for its
    /// collection: a row's, an area's, or none.
    static func part(of collection: String) -> TrackerCollection? {
        switch TrackerCollection(nsid: collection) {
        case .entry?: .entryPart
        case .folder?: .folderPart
        default: nil
        }
    }

    /// `personalSpaceOf(did)`.
    static func personalSpace(of did: String) -> String? {
        SpaceURI.build(authority: did, type: SpaceType.personal.nsid, skey: personalSkey)
    }

    /// `partRkey(p)`: the rkey a part shares with its entry or folder.
    static func rkey(of part: RepoRecord?) -> String? {
        guard let part else { return nil }
        return part.rkey.isEmpty ? SpaceURI.rkeyOf(part.uri) : part.rkey
    }

    // MARK: At enqueue

    /// May `record` be put as the area part `rkey` in `space`: `did`'s
    /// personal space, naming its own public folder of that rkey, with a list
    /// of members that names nothing kept anywhere but that space?
    static func isFolderPartRecordFor(_ record: JSONObject, space: String?, rkey: String?, did: String) -> Bool {
        guard let rkey, !rkey.isEmpty, FieldPrivacy.isPersonalSpaceURI(space, did: did),
              let folder = record["folder"]?.stringValue,
              JSText.utf8Equal(folder, buildAtUri(did: did, collection: TrackerCollection.folder.nsid, rkey: rkey)),
              let members = record["members"]?.arrayValue else { return false }
        let own = SpaceURI.spaceOf(space) ?? space
        return members.allSatisfy { member in
            guard let uri = member.stringValue else { return false }
            return !SpaceURI.isSpace(uri) || SpaceURI.spaceOf(uri).map { SpaceURI.sameRepo($0, own) } == true
        }
    }

    /// Does a public form row hold a private column's value that its stored
    /// entry (`prior`, its fields before this write) didn't? An old value may
    /// stay where it was when the part can't be written.
    static func carriesPrivateValue(_ record: JSONObject, prior: [JSONValue]?, tracker: TrackerRef?) -> Bool {
        guard record["trackerKind"]?.stringValue == Substrate.dataset.rawValue,
              let fields = record["fields"]?.arrayValue, let tracker else { return false }
        let keys = Set(FieldPrivacy.privateFieldKeys(tracker).map(CodeUnits.init))
        guard !keys.isEmpty else { return false }
        return fields.contains { value in key(of: value).map { keys.contains(CodeUnits($0)) } == true && prior?.contains(value) != true }
    }

    // MARK: An edit whose private values weren't kept

    /// The keys of the private values an edit typed that its write doesn't
    /// keep: each edited cell of a private column (or of one the row's part
    /// holds) that neither the public record nor the part being written holds
    /// as typed.
    static func unsavedPrivateKeys(_ tracker: TrackerRef?, edited: [JSONValue]?, record: JSONObject?,
                                   part: JSONObject?, row: EntryRef?) -> [String] {
        guard let edited, !edited.isEmpty else { return [] }
        let keys = Set((FieldPrivacy.privateFieldKeys(tracker) + FieldPrivacy.partKeys(of: row)).map(CodeUnits.init))
        guard !keys.isEmpty else { return [] }
        let kept = (record?["fields"]?.arrayValue ?? []) + (part?["fields"]?.arrayValue ?? [])
        return edited.compactMap { value in
            guard let key = key(of: value), keys.contains(CodeUnits(key)),
                  !kept.contains(where: { $0.objectValue?["key"]?.stringValue.map { JSText.utf8Equal($0, key) } == true
                          && cell($0) == cell(value) }) else { return nil }
            return key
        }
    }

    /// "Heart rate wasn’t saved: it’s kept in your private space, which isn’t
    /// available here.", or, for an edit made before this session read the
    /// parts, "…, which hasn’t loaded yet.": the value stays where it was.
    static func unsavedPrivateWords(_ tracker: TrackerRef?, keys: [String], reason: PartsHold = .unavailable) -> String {
        let columns = tracker?.value["fields"]?.arrayValue ?? []
        var seen: Set<CodeUnits> = []
        let labels = keys.filter { seen.insert(CodeUnits($0)).inserted }.map { key in
            let label = columns.first { $0.objectValue?["key"]?.stringValue.map { JSText.utf8Equal($0, key) } == true }?
                .objectValue?["label"]
            return JSText.trim(jsTruthy(label) ? jsString(label) : key)
        }
        let one = labels.count == 1
        let why = reason == .loading ? "hasn’t loaded yet" : "isn’t available here"
        return "\(joinNames(labels)) \(one ? "wasn’t" : "weren’t") saved: \(one ? "it’s" : "they’re") kept in your"
            + " private space, which \(why)."
    }

    /// "A, B and C".
    static func joinNames(_ names: [String]) -> String {
        guard names.count > 1, let last = names.last else { return names.first ?? "" }
        return "\(names.dropLast().joined(separator: ", ")) and \(last)"
    }

    // MARK: After a load that read everything

    /// The parts whose tracker `did` no longer has: well-formed, in its
    /// personal space, naming a form of its own that `trackers` doesn't hold.
    /// One whose entry alone is gone is not among them: the entry may still be
    /// on its way from another device, or come back with an Undo there.
    static func partsOfGoneTrackers(_ parts: [RepoRecord], trackers: [RepoRecord], did: String) -> [RepoRecord] {
        guard !parts.isEmpty else { return [] }
        let have = Set(trackers.map(\.uri))
        return parts.filter { part in
            guard FieldPrivacy.isPartRow(part, did: did),
                  FieldPrivacy.isPersonalSpaceURI(part.spaceURI, did: did),
                  let tracker = part.value["tracker"]?.stringValue,
                  let rkey = SpaceURI.rkeyOf(tracker), !rkey.isEmpty,
                  JSText.utf8Equal(tracker, buildAtUri(did: did, collection: TrackerCollection.dataset.nsid, rkey: rkey))
            else { return false }
            return !have.contains(tracker)
        }
    }

    /// `stillGone(seen, found, seq)`: of the parts a load found with no
    /// tracker, or no folder, those to delete. A load reads the parts a little
    /// after the trackers and folders they name, so one whose tracker isn't
    /// there may have been made with it, on another device, in between: it is
    /// deleted only when a load begun after one that found it so finds it so
    /// again. `seen`: a part's rkey to the newest load begun (`newest`) by the
    /// time it was first found; one no longer found is forgotten. `seq`: the
    /// load that found these.
    static func stillGone(_ seen: inout [String: Int], found: [RepoRecord], seq: Int, newest: Int) -> [RepoRecord] {
        let was = seen
        seen = [:]
        for part in found {
            guard let rkey = rkey(of: part) else { continue }
            seen[rkey] = was[rkey] ?? newest
        }
        return found.filter { part in rkey(of: part).flatMap { seen[$0] }.map { seq > $0 } ?? false }
    }

    // MARK: Cells

    private static func key(of value: JSONValue) -> String? {
        value.objectValue?["key"]?.stringValue
    }

    /// `cellOf`: what a cell says, whatever else it carries.
    static func cell(_ value: JSONValue) -> [JSONValue] {
        ["value", "text", "choice"].map { value.objectValue?[$0] ?? .null }
    }
}
