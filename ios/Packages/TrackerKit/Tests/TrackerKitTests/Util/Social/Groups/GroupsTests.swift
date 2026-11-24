import Foundation
import Testing
import TrackerKit

/// 06 §5.13's suite. This file holds the notes on a challenge
/// (`Util/Social/Groups/GroupsNotes.swift`): check-groups' notes group, which
/// 06 §5 has no rows of its own for, then every row of
/// `js-challenges-notes.json`. The rest of `Groups`, `GroupsJoin` and
/// `GroupsDraft` join this suite where they are built.
@Suite struct GroupsTests {
    private typealias X = JSChallengesFixture
    private typealias F = JSAnalyticsFixture

    private static let me = "did:plc:me"

    // MARK: - check-groups' notes

    /// The notes this device keeps until a read returns them are stored as
    /// the web stores them (`tracker-challenge-notes-<did>`: per challenge, a
    /// list of `{ uri, did, text, createdAt }`), so the cache codes the input
    /// type itself (review of 2l, round 1).
    @Test func keptNotesCodeAsTheWebKeepsThem() throws {
        let stored = Data(#"""
        {"at://did:plc:maker/to.atpota.tracker.challenge/3c":[{"uri":"at://did:plc:me/to.atpota.tracker.comment/3d","did":"did:plc:me","text":"Just now","createdAt":"2026-10-18T20:20:00Z"},{"text":"Sent offline"}]}
        """#.utf8)
        let kept = try JSONDecoder().decode([String: [ChallengeNoteInput]].self, from: stored)
        let list = try #require(kept["at://did:plc:maker/to.atpota.tracker.challenge/3c"])
        #expect(list == [
            ChallengeNoteInput(uri: "at://did:plc:me/to.atpota.tracker.comment/3d", did: Self.me, text: "Just now", createdAt: "2026-10-18T20:20:00Z"),
            ChallengeNoteInput(text: "Sent offline"),
        ])
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let written = try #require(String(data: try encoder.encode(list[0]), encoding: .utf8))
        #expect(written == #"{"createdAt":"2026-10-18T20:20:00Z","did":"did:plc:me","text":"Just now","uri":"at:\/\/did:plc:me\/to.atpota.tracker.comment\/3d"}"#)
        #expect(try JSONDecoder().decode([ChallengeNoteInput].self, from: try encoder.encode(list)) == list)
        #expect(GroupsNotes.mergeNotes(read: [], kept: list, myDid: Self.me).map(\.text) == ["Sent offline", "Just now"])
    }

    @Test func notesEachOnceOldestFirstYoursMarked() {
        let read = [
            ChallengeNoteInput(uri: "at://did:plc:mira/to.atpota.tracker.comment/3b", did: "did:plc:mira", text: "Out in the rain",
                               createdAt: "2026-10-17T08:00:00Z"),
            ChallengeNoteInput(uri: "at://\(Self.me)/to.atpota.tracker.comment/3a", did: Self.me, text: "Week one done", createdAt: "2026-10-12T19:00:00Z"),
            ChallengeNoteInput(uri: "at://did:plc:jonas/to.atpota.tracker.comment/3c", did: "did:plc:jonas", text: "   ",
                               createdAt: "2026-10-18T08:00:00Z"),
        ]
        let kept = [
            ChallengeNoteInput(uri: "at://\(Self.me)/to.atpota.tracker.comment/3a", did: Self.me, text: "Week one done", createdAt: "2026-10-12T19:00:00Z"),
            ChallengeNoteInput(uri: "at://\(Self.me)/to.atpota.tracker.comment/3d", did: Self.me, text: "Just now", createdAt: "2026-10-18T20:20:00Z"),
        ]
        let notes = GroupsNotes.mergeNotes(read: read, kept: kept, myDid: Self.me)
        #expect(notes.map(\.text) == ["Week one done", "Out in the rain", "Just now"])
        #expect(notes.map(\.mine) == [true, false, true])

        // A space read and the post's answer name the same record the same way.
        let sp = "at://did:plc:me/space/to.atpota.tracker.group/3grp"
        let note = ChallengeNoteInput(uri: "\(sp)/did:plc:rowan/to.atpota.tracker.comment/3x", did: "did:plc:rowan", text: "Go crew",
                                      createdAt: "2026-10-18T07:00:00Z")
        #expect(GroupsNotes.mergeNotes(read: [note], kept: [note], myDid: Self.me).count == 1)

        #expect(GroupsNotes.noteAuthor(notes[0], displayName: nil, handle: nil) == "You")
        #expect(GroupsNotes.noteAuthor(notes[1], displayName: "Mira Okafor", handle: "mira.bsky.social") == "Mira Okafor")
        #expect(GroupsNotes.noteAuthor(notes[1], displayName: "", handle: "mira.bsky.social") == "@mira.bsky.social")
        #expect(GroupsNotes.noteAuthor(notes[1], displayName: nil, handle: nil) == "Someone")
        #expect(GroupsNotes.noteAuthor(notes[1], displayName: nil, handle: nil, space: true) == "A member")
        #expect(GroupsNotes.notesPrivacy(visibility: "public") == "Notes are public, like the challenge.")
        #expect(GroupsNotes.notesPrivacy(visibility: "unlisted") == "Notes show to anyone who opens the challenge.")
        #expect(GroupsNotes.notesPrivacy(visibility: "unlisted", space: true) == "", "a group says it under its standings")
        #expect(GroupsNotes.noteMax == 1500)
    }

    @Test func aHandleLosesOneAt() {
        #expect(GroupsNotes.noteAuthor(nil, displayName: nil, handle: "@mira.bsky.social") == "@mira.bsky.social")
        #expect(GroupsNotes.noteAuthor(nil, displayName: nil, handle: "@@x") == "@@x")
        #expect(GroupsNotes.noteAuthor(nil, displayName: nil, handle: "@\u{301}x") == "@\u{301}x")
    }

    // MARK: - js-challenges-notes.json

    @Test func everyNoteRowAsTheJSAnswers() throws {
        let fixture = try X.load("js-challenges-notes")
        var rows = Mismatches()
        rows.check(GroupsNotes.noteMax, try F.int(fixture["max"]), "NOTE_MAX")

        func inputs(_ value: JSONValue?) throws -> [ChallengeNoteInput] {
            try F.rows(value).map { o in
                ChallengeNoteInput(uri: o["uri"]?.stringValue, did: o["did"]?.stringValue, text: o["text"]?.stringValue,
                                   createdAt: o["createdAt"]?.stringValue)
            }
        }
        for (i, row) in try F.rows(fixture["merges"]).enumerated() {
            let got = GroupsNotes.mergeNotes(read: try inputs(row["read"]), kept: try inputs(row["kept"]), myDid: row["me"]?.stringValue)
            let line = { (n: ChallengeNote) in [n.id, n.uri ?? "null", n.did ?? "null", n.text, n.createdAt, n.mine ? "mine" : "theirs"].joined(separator: " | ") }
            let want = try F.lists(row["r"]).map { c in
                [try F.string(c[0]), c[1].stringValue ?? "null", c[2].stringValue ?? "null", try F.string(c[3]), try F.string(c[4]),
                 try F.bool(c[5]) ? "mine" : "theirs"].joined(separator: " | ")
            }
            rows.checkLines(got.map(line), want, "mergeNotes \(i)")
        }
        for row in try F.rows(fixture["authors"]) {
            let note = row["mine"]?.boolValue.map { ChallengeNote(id: "n", uri: nil, did: nil, text: "x", createdAt: "", mine: $0) }
            let profile = row["profile"]?.objectValue
            let got = GroupsNotes.noteAuthor(note, displayName: profile?["displayName"]?.stringValue, handle: profile?["handle"]?.stringValue,
                                             space: row["space"]?.boolValue ?? false)
            rows.checkText(got, try F.string(row["r"]), "noteAuthor \(row)")
        }
        for row in try F.rows(fixture["privacy"]) {
            let got = GroupsNotes.notesPrivacy(visibility: row["visibility"]?.stringValue, space: row["space"]?.boolValue ?? false)
            rows.checkText(got, try F.string(row["r"]), "notesPrivacy \(row)")
        }
        rows.report("js-challenges-notes")
        X.note("notes", rows)
    }
}
