// The shape a check-in's setup is written in (docs/ios/port/02-store.md
// vectors §5.9). The occurrence's key is `RecordKeyTests`'.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct CheckinSetupNormalizeTests {
    typealias V = StoreVectors
    typealias N = CheckinSetupNormalize
    static let now = "2026-10-18T19:20:00.000Z"
    static let a = V.uri("number", "a")

    private func pauses(_ text: String) -> JSONValue {
        .array(N.cleanPauses(V.json(text), cal: V.london).map { .object($0.raw) })
    }

    // MARK: Pauses

    @Test func cleanPauses() {
        #expect(pauses("""
        [{"start":"2026-10-10","end":"2026-10-12"},{"start":"bad"},{"start":"2026-10-05"},
         {"start":"2026-10-14","end":"2026-10-13"},{"start":"2026-10-15","end":"2026-10-15"},null]
        """) == [["start": "2026-10-05"], ["start": "2026-10-10", "end": "2026-10-12"]])
        #expect(pauses(#""nope""#) == [])
        #expect(N.cleanPauses(nil, cal: V.london).isEmpty)
        #expect(pauses(#"[{"start":"2026-10-10","end":null,"x":1}]"#) == [["start": "2026-10-10"]])
        #expect(pauses(#"[{"start":"2026-10-10","end":"later"}]"#) == [], "an end it can't read")
    }

    @Test func theNewestPauses() throws {
        let days = try (0 ..< 70).map { try #require(GoalPace.addDays("2026-01-01", $0, cal: V.london)) }
        let kept = N.cleanPauses(.array(days.map { ["start": .string($0)] }), cal: V.london)
        #expect(kept.count == 64 && kept.first?.start == "2026-01-07" && kept.last?.start == days.last)
    }

    @Test func endPauses() {
        let open = V.json("""
        [{"start":"2026-10-10"},{"start":"2026-10-01","end":"2026-10-30"},
         {"start":"2026-10-01","end":"2026-10-02"},{"start":"2026-10-19"}]
        """).arrayValue!.map { PauseStretch(raw: $0.objectValue!) }
        #expect(N.endPauses(open, at: Self.now, cal: V.london).map(\.raw) == [
            ["start": "2026-10-01", "end": .string(Self.now)], ["start": "2026-10-01", "end": "2026-10-02"],
            ["start": "2026-10-10", "end": .string(Self.now)],
        ])
    }

    // MARK: The schedule

    @Test func schedule() {
        let rows: [(String, String)] = [
            ("null", #"{"kind":"anytime"}"#), ("{}", #"{"kind":"anytime"}"#),
            (#"{"kind":"anytime","count":3}"#, #"{"kind":"anytime"}"#),
            (#"{"kind":"times","count":"30","days":[7,1,1,9,"3",0],"times":["07:00"]}"#, #"{"kind":"times","count":24,"days":[1,3,7]}"#),
            (#"{"kind":"count","count":0,"period":"month"}"#, #"{"kind":"count","count":1,"period":"day"}"#),
            (#"{"kind":"count","count":2.7,"period":"week"}"#, #"{"kind":"count","count":2,"period":"week"}"#),
            (#"{"kind":"random","count":"x","days":[],"window":{"from":"09:00"}}"#, #"{"kind":"random","count":1}"#),
            (#"{"kind":"lunar","phase":"full","times":["x"]}"#, #"{"kind":"lunar","phase":"full"}"#),
            (#"{"kind":"","count":5}"#, #"{"kind":"anytime"}"#),
            (#"{"kind":"times","count":-4,"extra":"kept"}"#, #"{"kind":"times","extra":"kept","count":1}"#),
        ]
        for (given, wanted) in rows { #expect(N.schedule(V.json(given)).raw == V.object(wanted), "\(given)") }
        #expect(N.schedule(nil).raw == ["kind": "anytime"])
    }

    // MARK: A check-in

    @Test func aCheckin() {
        func check(_ text: String) -> JSONObject? { N.checkin(V.json(text), now: Self.now, cal: V.london)?.raw }
        #expect(check("""
        {"id":"evening","name":"  Evening  ","trackers":["\(Self.a)"],"schedule":{"kind":"times","count":1,"times":["20:30"]},
         "remind":true,"later":[],"paused":false,"pauses":[{"start":"2026-10-10"}],"futureField":1}
        """) == V.object("""
        {"id":"evening","name":"Evening","trackers":["\(Self.a)"],"schedule":{"kind":"times","count":1},
         "pauses":[{"start":"2026-10-10","end":"\(Self.now)"}],"futureField":1}
        """))
        #expect(check(#"{"id":"m","name":"M","paused":true,"pauses":[{"start":"2026-10-10"}]}"#)
            == V.object(#"{"id":"m","name":"M","paused":true,"pauses":[{"start":"2026-10-10"}],"trackers":[],"schedule":{"kind":"anytime"}}"#))
        #expect(check(#"{"id":"","name":"x"}"#) == nil && check("5") == nil && check("null") == nil)
    }

    @Test func names() {
        let name = N.clampedName(.string(String(repeating: "😀", count: 70)))
        #expect(name.unicodeScalars.count == 64 && name.utf16.count == 128)
        #expect(N.clampedName("  Lunch  ") == "Lunch" && N.clampedName(nil).isEmpty && N.clampedName(5) == "5")
    }

    @Test func trackers() {
        let list = V.uri("list", "l"), space = V.uri(in: V.personal, "number", "s")
        #expect(N.cleanTrackers([.string(Self.a), "x", 5, .string(Self.a), .string(space), .string(list)]) == [Self.a, list])
        #expect(N.cleanTrackers(.array((0 ..< 70).map { .string(V.uri("number", "t\($0)")) })).count == 64)
        #expect(N.cleanTrackers("x").isEmpty)
    }

    // MARK: Ids

    @Test func newIDs() {
        let used: Set = ["morning", "evening", "evening-2", "night"], tid = "3ktidtidtidaa"
        let rows: [(String?, String)] = [
            (nil, tid), ("", tid), ("---", tid), ("Morning", "morning-2"), ("evening", "evening-3"), ("Night", "night-2"),
            ("  Lunch Break! ", "lunch-break"), ("Café au lait", "caf-au-lait"),
            (String(repeating: "A", count: 40), String(repeating: "a", count: 28)), ("x--y__z", "x-y-z"),
            ("-lead", "lead"), ("trail-", "trail"),
        ]
        for (wanted, id) in rows { #expect(N.newID(wanted, used: used) { tid } == id, "\(wanted ?? "nil")") }
        let taken = Set(["m"] + (2 ..< 1000).map { "m-\($0)" })
        #expect(N.newID("m", used: taken) { tid } == tid)
    }

    @Test func reorder() {
        #expect(N.reorder(["a", "b", "c", "d"], by: ["c", "x", "a", "c"]) { $0 } == ["c", "a", "b", "d"])
        #expect(N.reorder([String](), by: ["a"]) { $0 }.isEmpty)
    }
}
