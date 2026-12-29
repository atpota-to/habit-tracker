// Deterministic rkeys and occurrence rkeys (docs/ios/port/01-model.md §3.3,
// §4.12, vectors §6.2; 04 §2.1.5 and its rkey rows; 03's
// `occurrenceRkey` row). The rows marked Node were computed by Node 22 over
// tid.js and checkin.js (`TZ=Europe/London`).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct RecordKeyTests {
    static func isRkey(_ s: String) -> Bool {
        s.utf8.count == 13 && s.utf8.allSatisfy { (0x61 ... 0x7a).contains($0) || (0x32 ... 0x37).contains($0) }
    }

    // MARK: deterministicEntryRkey

    @Test func entryRkeys() {
        let rows: [(String, String, String)] = [
            ("at://did:plc:abc/app.ethogram.number/3kabc", "2026-10-20", "2txl73lyvcvk5"),
            ("at://did:plc:abc/app.ethogram.number/3kabc", "2026-10-21", "7wi2fje4fpvs6"),
            ("at://did:plc:x/app.ethogram.number/ü", "2028-02-29", "3fxk7igiikzfk"),
            ("at:space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.number/secret",
             "2026-01-01", "vi6xmr2dze5u7"),
            ("at:space/did:plc:rowan/app.ethogram.group/3kgrp/did:plc:me/app.ethogram.number/km",
             "2026-10-18", "elq4yj4ckjloh"),
            ("", "", "zps47x34eemkt"),
        ]
        for (uri, date, want) in rows {
            let got = deterministicEntryRkey(trackerUri: uri, date: date)
            #expect(got == want, "\(uri) | \(date)")
            #expect(Self.isRkey(got))
        }
        #expect(deterministicEntryRkey(trackerUri: "", date: "") == deterministicRkey("|"))
    }

    // MARK: deterministicRkey and the one-per-subject rkeys

    @Test func rkeys() {
        let rows: [(String, String)] = [
            ("did:plc:me|did:plc:you", "fkssprjrygurv"),
            ("did:plc:me|at://did:plc:you/app.ethogram.entry/3kabc", "cpkp7kg7xvj5v"),
            ("did:plc:me|at://did:plc:you/app.ethogram.challenge/3kxyz", "7eriigeope2v5"),
            ("", "4oymiquy7qobj"), ("hello", "ftze3os7wcrq4"),
            // Node: UTF-8 bytes, so a precomposed é and e + U+0301 differ
            ("😀", "6bcdunbml32up"), ("e\u{301}", "x4jhm6ypfjlle"), ("\u{e9}", "jkmvk7sagpbvh"),
        ]
        for (input, want) in rows {
            let got = deterministicRkey(input)
            #expect(got == want, "\(input)")
            #expect(Self.isRkey(got))
        }
    }

    @Test func subjectRkeys() {
        #expect(followRkey(myDid: "did:plc:me", subjectDid: "did:plc:you") == "fkssprjrygurv")
        #expect(blockRkey(myDid: "did:plc:me", subjectDid: "did:plc:you") == "fkssprjrygurv")
        #expect(likeRkey(myDid: "did:plc:me", subjectUri: "at://did:plc:you/app.ethogram.entry/3kabc")
            == "cpkp7kg7xvj5v")
        #expect(participantRkey(myDid: "did:plc:me", challengeUri: "at://did:plc:you/app.ethogram.challenge/3kxyz")
            == "7eriigeope2v5")
    }

    // MARK: occurrence rkeys

    @Test func occurrenceRkeys() {
        let a32 = String(repeating: "a", count: 32)
        let ok: [(String?, String?, Int?, String)] = [
            // 01 §6.2
            ("morning", "2026-10-20", 1, "morning-2026-10-20-1"),
            ("3kabcdefghijk", "2026-10-20", 99, "3kabcdefghijk-2026-10-20-99"),
            // 04
            ("evening", "2026-10-18", 1, "evening-2026-10-18-1"),
            ("weekend-review", "2026-10-17", 12, "weekend-review-2026-10-17-12"),
            // 03
            ("evening", "2026-10-18", 2, "evening-2026-10-18-2"),
            // Node
            ("m", "0100-01-01", 1, "m-0100-01-01-1"), ("m", "2028-02-29", 1, "m-2028-02-29-1"),
            ("m", "2000-02-29", 1, "m-2000-02-29-1"), ("m", "9999-12-31", 99, "m-9999-12-31-99"),
            ("a-", "2026-10-18", 3, "a--2026-10-18-3"), ("0", "2026-10-18", 1, "0-2026-10-18-1"),
        ]
        for (id, date, n, want) in ok {
            #expect(occurrenceRkey(checkinId: id, date: date, n: n) == want, "\(want)")
        }
        let longest = occurrenceRkey(checkinId: String(repeating: "a", count: 31) + "z", date: "2026-10-18", n: 99)
        #expect(longest?.utf8.count == 46)

        let refused: [(String?, String?, Int?)] = [
            // 01 §6.2
            ("Morning", "2026-10-20", 1), ("-x", "2026-10-20", 1), (a32 + "a", "2026-10-20", 1),
            ("m", "2026-1-2", 1), ("m", "2026-10-20", 0), ("m", "2026-10-20", 100),
            // 04
            ("evening", "2026-02-30", 1), ("my_id", "2026-10-18", 1), ("", "2026-10-18", 1), (nil, "2026-10-18", 1),
            ("evening", "2026-1-5", 1), ("evening", nil, 1), ("evening", "2026-10-18", nil),
            // 03
            ("Evening", "2026-10-18", 2), ("evening", "2026-10-18", 0),
            // Node: years below 100 (JS reads them as 1900 + y), impossible days, Unicode digits
            ("m", "0050-01-01", 1), ("m", "0099-12-31", 1), ("m", "0000-01-01", 1), ("m", "2100-02-29", 1),
            ("m", "2026-00-10", 1), ("m", "2026-12-00", 1), ("m", "2026-13-01", 1), ("m", "２０２６-10-20", 1),
            ("m", "2026-10-18T00:00", 1), ("m", " 2026-10-18", 1), ("m", "2026-10-18", -1),
        ]
        for (id, date, n) in refused {
            #expect(occurrenceRkey(checkinId: id, date: date, n: n) == nil, "\(String(describing: id)), \(String(describing: date)), \(String(describing: n))")
        }
    }

    @Test func checkinIds() {
        let rows: [(String?, Bool)] = [
            (String(repeating: "a", count: 32), true), (String(repeating: "a", count: 33), false), ("A", false),
            ("a b", false),
            // Node
            ("a-", true), ("0", true), ("a\n", false), ("ａ", false), ("", false), (nil, false), ("-a", false),
            ("morning", true), ("3kabcdefghijk", true), ("é", false),
        ]
        for (id, want) in rows {
            #expect(isValidCheckinId(id) == want, "\(String(describing: id))")
        }
    }
}
