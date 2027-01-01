// What may be queued for the public repo, and what is said of a private value
// that wasn't kept (docs/ios/port/02-store.md §1.20, §2.26). Asserted by hand
// here; the same code answered as `trackerStore.js` does over random rows.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct PartBackstopTests {
    typealias V = StoreVectors

    static let ride = V.row("dataset", "ride", ["fields": [
        ["key": "km", "type": "number", "label": "Distance"],
        ["key": "hr", "type": "number", "label": "Heart rate", "visibility": "private"],
        ["key": "mood", "type": "text", "label": " Mood ", "visibility": "private"],
        ["key": "kg", "type": "number", "visibility": "private"],
    ]])
    static let body = V.uri("folder", "body")

    private func row(_ fields: [JSONValue], kind: String = "dataset") -> JSONObject {
        ["trackerKind": .string(kind), "tracker": .string(Self.ride.uri), "fields": .array(fields)]
    }

    @Test func aFolderPart() {
        func ok(_ folder: JSONValue, _ members: JSONValue?, space: String? = V.personal, rkey: String? = "body") -> Bool {
            var record: JSONObject = ["folder": folder]
            record["members"] = members
            return PartBackstop.isFolderPartRecordFor(record, space: space, rkey: rkey, did: V.me)
        }
        let inside: JSONValue = .string(V.uri(in: V.personal, "number", "pulse"))
        let run: JSONValue = .string(V.uri("number", "run"))
        #expect(ok(.string(Self.body), [run, inside]) && ok(.string(Self.body), []))
        #expect(!ok(.string(Self.body), [run, inside], space: V.group) && !ok(.string(Self.body), [], space: nil))
        #expect(!ok(.string(Self.body), [], rkey: "mind") && !ok(.string(Self.body), [], rkey: nil))
        #expect(!ok("at://did:plc:mira/app.ethogram.folder/body", []) && !ok(.null, []) && !ok(.string(Self.body), nil))
        #expect(!ok(.string(Self.body), [.string(V.uri(in: V.group, "number", "crew"))]) && !ok(.string(Self.body), [5]))
    }

    @Test func aPrivateValue() {
        func carries(_ fields: [JSONValue], prior: [JSONValue]? = nil, kind: String = "dataset", tracker: TrackerRef? = PartBackstopTests.ride) -> Bool {
            PartBackstop.carriesPrivateValue(row(fields, kind: kind), prior: prior, tracker: tracker)
        }
        let km: JSONValue = ["key": "km", "value": 10], hr: JSONValue = ["key": "hr", "value": 150]
        #expect(!carries([km]) && carries([km, hr]) && !carries([km, hr], prior: [hr]))
        #expect(carries([hr], prior: [["key": "hr", "value": 151]]))
        #expect(!carries([hr], kind: "number") && !carries([hr], tracker: nil))
    }

    @Test func whatAnEditCouldntKeep() {
        let hr: JSONValue = ["key": "hr", "value": 150], mood: JSONValue = ["key": "mood", "text": "good"]
        func unsaved(_ edited: [JSONValue]?, record: [JSONValue] = [], part: [JSONValue]? = nil, row: EntryRef? = nil) -> [String] {
            PartBackstop.unsavedPrivateKeys(Self.ride, edited: edited, record: ["fields": .array(record)],
                                            part: part.map { ["fields": .array($0)] }, row: row)
        }
        #expect(unsaved([["key": "km", "value": 10], hr, mood]) == ["hr", "mood"])
        #expect(unsaved([hr, mood], part: [hr]) == ["mood"] && unsaved([hr], record: [hr]) == [])
        #expect(unsaved([hr], part: [["key": "hr", "value": 149]]) == ["hr"] && unsaved(nil) == [])
        // One the row's part holds, though its column isn't private any more.
        var held = V.row("entry", "r")
        held.part = JoinedPart(uri: "", rkey: "r", space: V.personal, value: ["fields": [["key": "old", "value": 1]]], entryFields: [])
        #expect(unsaved([["key": "old", "value": 2]], row: held) == ["old"])
    }

    @Test func theWords() {
        func words(_ keys: [String], _ reason: PartsHold = .unavailable) -> String {
            PartBackstop.unsavedPrivateWords(Self.ride, keys: keys, reason: reason)
        }
        #expect(words(["hr"]) == "Heart rate wasn’t saved: it’s kept in your private space, which isn’t available here.")
        #expect(words(["hr", "hr", "mood"], .loading)
            == "Heart rate and Mood weren’t saved: they’re kept in your private space, which hasn’t loaded yet.")
        #expect(words(["hr", "mood", "kg"])
            == "Heart rate, Mood and kg weren’t saved: they’re kept in your private space, which isn’t available here.")
    }

    @Test func whatIsGone() {
        func part(_ tracker: String, _ rkey: String, space: String? = V.personal) -> RepoRecord {
            V.row("entryPart", rkey, space: space, ["entry": .string(V.uri("entry", rkey)), "tracker": .string(tracker), "fields": []])
        }
        let gone = V.uri("dataset", "gone")
        let parts = [part(Self.ride.uri, "a"), part(gone, "b"), part(gone, "c", space: V.group), part(V.uri("number", "gone"), "d"),
                     part("at://did:plc:mira/app.ethogram.dataset/gone", "e")]
        #expect(PartBackstop.partsOfGoneTrackers(parts, trackers: [Self.ride], did: V.me).map(\.rkey) == ["b"])

        func area(_ rkey: String, _ folder: String, space: String? = V.personal) -> RepoRecord {
            V.row("folderPart", rkey, space: space, ["folder": .string(folder), "members": []])
        }
        let areas = [area("body", Self.body), area("mind", V.uri("folder", "mind")), area("x", V.uri("folder", "mind")),
                     area("mind", V.uri("folder", "mind"), space: V.group)]
        #expect(Areas.partsOfGoneFolders(areas, folders: [V.row("folder", "body")], did: V.me) == [areas[1]])
    }

    /// `stillGone`: a part found with no tracker is deleted only by a load
    /// begun after one that found it so (web-faults AY).
    @Test func stillGone() {
        func part(_ rkey: String) -> RepoRecord {
            V.row("entryPart", rkey, space: V.personal, ["entry": .string(V.uri("entry", rkey)), "fields": []])
        }
        let a = part("a"), b = part("b")
        var seen: [String: Int] = [:]
        // Load 1 finds it: nothing yet, and no later load has begun.
        #expect(PartBackstop.stillGone(&seen, found: [a], seq: 1, newest: 1).isEmpty && seen == ["a": 1])
        // Load 2 finds it too, and another: only the first goes.
        #expect(PartBackstop.stillGone(&seen, found: [a, b], seq: 2, newest: 2) == [a] && seen == ["a": 1, "b": 2])
        // Not found by load 3: forgotten, so load 4 begins again.
        #expect(PartBackstop.stillGone(&seen, found: [b], seq: 3, newest: 3) == [b] && seen == ["b": 2])
        #expect(PartBackstop.stillGone(&seen, found: [a], seq: 4, newest: 4).isEmpty && seen == ["a": 4])
        // Two loads at once: the second had begun when the first found it, so
        // its reads may be as old. The one after both decides.
        seen = [:]
        #expect(PartBackstop.stillGone(&seen, found: [a], seq: 5, newest: 6).isEmpty && seen == ["a": 6])
        #expect(PartBackstop.stillGone(&seen, found: [a], seq: 6, newest: 6).isEmpty)
        #expect(PartBackstop.stillGone(&seen, found: [a], seq: 7, newest: 7) == [a])
        // Nothing found forgets everything.
        #expect(PartBackstop.stillGone(&seen, found: [], seq: 8, newest: 8).isEmpty && seen.isEmpty)
    }
}
