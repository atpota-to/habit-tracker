import Foundation
import Testing
import TrackerKit

/// 01 §6.2, the vectors 03 and 04 give for the same two check-in functions
/// (00 §4.1 makes them one), then every row of `js-ids-keys.json`.
@Suite struct RecordKeyTests {
    private static let hashAlphabet = "abcdefghijklmnopqrstuvwxyz234567"

    @Test func deterministicEntryRkeyVectors() {
        let rows: [(String, String, String)] = [
            ("at://did:plc:abc/to.atpota.tracker.number/3kabc", "2026-10-20", "p253xkuz3ucjy"),
            ("at://did:plc:abc/to.atpota.tracker.number/3kabc", "2026-10-21", "xc2ooupzshqq6"),
            ("at://did:plc:x/to.atpota.tracker.number/\u{FC}", "2028-02-29", "vdtsmhirn5bgq"),     // ü, as one code point
            ("at://did:plc:me/space/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.number/secret", "2026-01-01",
             "rhuikn6iqzasp"),
            ("", "", "zps47x34eemkt"),                 // the hash of the one-character string "|"
        ]
        for (uri, date, want) in rows {
            let key = deterministicEntryRkey(trackerUri: uri, date: date)
            #expect(key == want, "\(uri) on \(date)")
            #expect(JSIdsFixture.isKey(key, alphabet: Self.hashAlphabet))
        }
        #expect(deterministicRkey("|") == "zps47x34eemkt")
    }

    @Test func deterministicRkeyVectors() {
        let rows: [(String, String)] = [
            ("did:plc:me|did:plc:you", "fkssprjrygurv"),                                              // follow, block
            ("did:plc:me|at://did:plc:you/to.atpota.tracker.entry/3kabc", "2g4n4xx4fwnxf"),            // like
            ("did:plc:me|at://did:plc:you/to.atpota.tracker.challenge/3kxyz", "ydbgju7hzld2u"),        // participant
            ("", "4oymiquy7qobj"),
            ("hello", "ftze3os7wcrq4"),
        ]
        for (input, want) in rows {
            let key = deterministicRkey(input)
            #expect(key == want, "\(input)")
            #expect(JSIdsFixture.isKey(key, alphabet: Self.hashAlphabet))
        }
    }

    /// The four named keys are the formulas of 01 §3.3.
    @Test func socialKeys() {
        #expect(followRkey(myDid: "did:plc:me", subjectDid: "did:plc:you") == "fkssprjrygurv")
        #expect(blockRkey(myDid: "did:plc:me", subjectDid: "did:plc:you") == "fkssprjrygurv")
        #expect(likeRkey(myDid: "did:plc:me", subjectUri: "at://did:plc:you/to.atpota.tracker.entry/3kabc") == "2g4n4xx4fwnxf")
        #expect(participantRkey(myDid: "did:plc:me", challengeUri: "at://did:plc:you/to.atpota.tracker.challenge/3kxyz")
            == "ydbgju7hzld2u")
        // Who follows whom matters: the key is not the same the other way round.
        #expect(followRkey(myDid: "did:plc:you", subjectDid: "did:plc:me") != "fkssprjrygurv")
    }

    /// The bytes hashed are the string's own: one letter spelled two ways is
    /// two keys in JS, where Swift's `==` calls the strings equal.
    @Test func spellingsAreKeptApart() {
        let composed = "at://did:plc:x/to.atpota.tracker.number/\u{FC}"
        let decomposed = "at://did:plc:x/to.atpota.tracker.number/u\u{308}"
        #expect(composed == decomposed)
        #expect(deterministicEntryRkey(trackerUri: composed, date: "2028-02-29") == "vdtsmhirn5bgq")
        #expect(deterministicEntryRkey(trackerUri: decomposed, date: "2028-02-29") == "jum27soyt7gtc")
    }

    @Test func occurrenceRkeyVectors() {
        // 01 §6.2
        #expect(occurrenceRkey(checkinId: "morning", date: "2026-10-20", n: 1) == "morning-2026-10-20-1")
        #expect(occurrenceRkey(checkinId: "3kabcdefghijk", date: "2026-10-20", n: 99) == "3kabcdefghijk-2026-10-20-99")
        #expect(occurrenceRkey(checkinId: "Morning", date: "2026-10-20", n: 1) == nil)                  // uppercase
        #expect(occurrenceRkey(checkinId: "-x", date: "2026-10-20", n: 1) == nil)
        #expect(occurrenceRkey(checkinId: "a" + String(repeating: "b", count: 32), date: "2026-10-20", n: 1) == nil)   // 33 characters
        #expect(occurrenceRkey(checkinId: "m", date: "2026-1-2", n: 1) == nil)
        #expect(occurrenceRkey(checkinId: "m", date: "2026-10-20", n: 0) == nil)
        #expect(occurrenceRkey(checkinId: "m", date: "2026-10-20", n: 100) == nil)
        // The date is a day the calendar has (checkin.js#isDay), not only its shape.
        #expect(occurrenceRkey(checkinId: "m", date: "2026-02-30", n: 1) == nil)
        #expect(occurrenceRkey(checkinId: "m", date: "2028-02-29", n: 1) == "m-2028-02-29-1")
        #expect(occurrenceRkey(checkinId: "m", date: "2026-02-29", n: 1) == nil)
        #expect(occurrenceRkey(checkinId: "m", date: "0099-12-31", n: 1) == nil)                         // JS reads the year as 1999
        #expect(occurrenceRkey(checkinId: "m", date: "0100-01-01", n: 1) == "m-0100-01-01-1")
        // 2026-10-20 in Arabic-Indic digits: JS \d is an ASCII digit.
        #expect(occurrenceRkey(checkinId: "m", date: "\u{662}\u{660}\u{662}\u{666}-\u{661}\u{660}-\u{662}\u{660}", n: 1) == nil)

        // 04 §5 (check-checkin's rkeys) and 03 §5 (the reminder planner's).
        #expect(occurrenceRkey(checkinId: "evening", date: "2026-10-18", n: 1) == "evening-2026-10-18-1")
        #expect(occurrenceRkey(checkinId: "evening", date: "2026-10-18", n: 2) == "evening-2026-10-18-2")
        #expect(occurrenceRkey(checkinId: "weekend-review", date: "2026-10-17", n: 12) == "weekend-review-2026-10-17-12")
        let longest = String(repeating: "a", count: 31) + "z"
        #expect(occurrenceRkey(checkinId: longest, date: "2026-10-18", n: 99)?.count == 46)
        for id in [String(repeating: "a", count: 33), "Evening", "-evening", "my_id", ""] {
            #expect(occurrenceRkey(checkinId: id, date: "2026-10-18", n: 1) == nil, "id \(id)")
        }
        #expect(occurrenceRkey(checkinId: "evening", date: "2026-1-5", n: 1) == nil)
        #expect(occurrenceRkey(checkinId: "evening", date: "2026-10-18", n: 0) == nil)
        #expect(occurrenceRkey(checkinId: "evening", date: "2026-10-18", n: -1) == nil)
    }

    @Test func isValidCheckinIdVectors() {
        #expect(isValidCheckinId(String(repeating: "a", count: 32)))
        #expect(!isValidCheckinId(String(repeating: "a", count: 33)))
        #expect(!isValidCheckinId("A"))
        #expect(!isValidCheckinId("a b"))
        #expect(isValidCheckinId("morning"))
        #expect(isValidCheckinId("0"))
        #expect(isValidCheckinId("a-"))
        #expect(isValidCheckinId("a--b"))
        #expect(!isValidCheckinId(""))
        #expect(!isValidCheckinId("-a"))
        #expect(!isValidCheckinId("my_id"))
        #expect(!isValidCheckinId("ab\n"))                  // JS `$` is the end of the string, not of a line
        #expect(!isValidCheckinId("\u{E9}vening"))
        #expect(!isValidCheckinId("a\u{301}"))
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var entryRkey: [Entry]
        var rkey: [Key]
        var occurrence: [Occurrence]
        var checkinId: [CheckinId]
        struct Entry: Decodable { var uri: String; var date: String; var rkey: String }
        struct Key: Decodable { var input: String; var rkey: String }
        struct Occurrence: Decodable { var id: String; var date: String; var n: Int; var rkey: String? }
        struct CheckinId: Decodable { var id: String; var valid: Bool }
    }

    @Test func hashedKeysMatchTidJS() throws {
        let fixture: Fixture = try JSIdsFixture.load("keys")
        var rows = Mismatches()
        for row in fixture.entryRkey {
            rows.check(deterministicEntryRkey(trackerUri: row.uri, date: row.date), row.rkey, "deterministicEntryRkey(\(row.uri), \(row.date))")
        }
        for row in fixture.rkey {
            rows.check(deterministicRkey(row.input), row.rkey, "deterministicRkey(\(row.input.prefix(60)))")
        }
        rows.report("deterministicEntryRkey and deterministicRkey")
    }

    @Test func occurrenceKeysMatchCheckinJS() throws {
        let fixture: Fixture = try JSIdsFixture.load("keys")
        var rows = Mismatches()
        var made = 0
        for row in fixture.occurrence {
            if row.rkey != nil { made += 1 }
            rows.checkText(occurrenceRkey(checkinId: row.id, date: row.date, n: row.n), row.rkey,
                           "occurrenceRkey(\(row.id.debugDescription), \(row.date.debugDescription), \(row.n))")
        }
        for row in fixture.checkinId {
            rows.check(isValidCheckinId(row.id), row.valid, "isValidCheckinId(\(row.id.debugDescription))")
        }
        rows.report("occurrenceRkey and isValidCheckinId")
        // Both answers are well represented.
        #expect(made > 100)
        #expect(fixture.occurrence.count - made > 100)
    }
}
