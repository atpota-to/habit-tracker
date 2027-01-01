// The landing's sample week, pressed: `src/utils/landingPlay.js`
// (docs/ios/port/05-utils-trackers.md §2.32.3, §5.13.6; check-welcome.mjs,
// "landing play"). `landing-play-london.json` is the JS's own answers: the
// board as it opens at the bench's four visits, and after each press of a
// script at the first.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct LandingPlayTests {
    private static let cal = LandingTests.cal
    private static let locale = Locale(identifier: "en_US")
    private static let viewer = UnitsViewer(system: .metric, did: nil)

    private static func fixture() throws -> JSONObject {
        try #require(try TrackerJSON.decode(Fixtures.data("landing-play-london.json")).objectValue)
    }

    private static func screen(_ now: Date) -> LandingScreen {
        LandingModel.model(now: now, cal: cal, locale: locale, viewer: viewer)
    }

    private static func date(_ millis: JSONValue?) -> Date { Date(timeIntervalSince1970: jsNumber(millis) / 1000) }

    private static func played(_ m: LandingScreen, _ play: LandingPlay, _ now: Date) -> LandingPlayed {
        LandingPlayRules.played(m, play, now: now, cal: cal, locale: locale, viewer: viewer)
    }

    // MARK: As the JS writes them

    private static func number(_ n: Double) -> JSONValue { n == n.rounded() && abs(n) < 0x1p53 ? .int(Int(n)) : .double(n) }
    private static func numbers(_ values: [Double?]) -> JSONValue { .array(values.map { $0.map(number) ?? .null }) }
    private static func text(_ s: String?) -> JSONValue { s.map(JSONValue.string) ?? .null }

    private static func word(_ day: DayBoxState) -> JSONValue {
        switch day {
        case .done: "done"
        case .missed: "missed"
        case .pending: "pending"
        case .future: "future"
        case .todo: "todo"
        }
    }

    private static func json(_ chart: TileChart?) -> JSONValue {
        switch chart {
        case nil: return .null
        case .bars(let b):
            let pending: JSONValue = switch b.pending {
            case .none: 0
            case .half: "half"
            case .amount(let n): number(n)
            }
            return ["values": numbers(b.values), "todayIndex": b.todayIndex.map(JSONValue.int) ?? .null, "pending": pending,
                    "label": .string(b.label)]
        case .ring(let value, let max, let label):
            return ["value": number(value), "max": number(max), "label": .string(label)]
        case .boxes(let days): return ["days": .array(days.map(word))]
        case .steps(let days, let columns): return ["days": .array(days.map(word)), "columns": .int(columns)]
        case .line(let l):
            return ["values": numbers(l.values), "min": number(l.min), "max": number(l.max), "pending": .bool(l.pending),
                    "baseline": l.baseline.map(number) ?? .null, "label": .string(l.label)]
        case .split(let segments, let label):
            return ["segments": .array(segments.map { ["title": .string($0.title), "value": number($0.value), "display": text($0.display)] }),
                    "label": .string(label)]
        case .trend(let values, _, let label): return ["values": numbers(values), "label": .string(label)]
        case .quote(let text, let when): return ["text": .string(text), "when": .string(when)]
        case .session: return "a session"
        }
    }

    private static func json(_ t: LandingPlayedTile) -> JSONValue {
        let m = t.model
        return [
            "rkey": .string(t.tracker.rkey), "name": .string(t.tracker.tracker.name), "kind": .string(m.kind.rawValue),
            "value": .string(m.value), "unit": .string(m.unit), "meta": .string(m.meta), "metaShort": .string(m.metaShort),
            "note": .string(m.note), "deskNote": text(m.deskNote), "caption": .string(m.caption), "summary": .string(m.summary),
            "chart": json(m.chart),
            "action": m.action.map { ["step": number($0.step), "label": .string($0.label)] } ?? .null,
            "press": t.press.map { ["key": .string($0.key), "label": .string($0.label), "pressed": $0.pressed.map(JSONValue.bool) ?? .null] }
                ?? .null,
            "clock": t.clock.map { ["running": .bool($0.running), "text": .string($0.text), "spoken": text($0.spoken)] } ?? .null,
        ]
    }

    private static func json(_ c: LandingChallenge) -> JSONValue {
        ["name": .string(c.name), "meta": .string(c.meta), "unit": .string(c.unit), "color": .string(c.color.rawValue),
         "rows": .array(c.rows.map {
             ["id": .string($0.id), "rank": .int($0.rank), "name": .string($0.name), "initials": text($0.initials),
              "value": .string($0.value), "fraction": number($0.fraction), "you": .bool($0.you)]
         }),
         "line": .string(c.line)]
    }

    private static func json(_ b: LandingPlayed) -> JSONValue { ["tiles": .array(b.tiles.map(json)), "challenge": json(b.challenge)] }

    private static func json(_ r: LandingPlayRoom) -> JSONValue {
        ["run": number(r.run), "water": .int(r.water), "stretch": .bool(r.stretch), "moods": .array(r.moods.map(number)),
         "steps": .int(r.steps), "reading": .bool(r.reading)]
    }

    private static func json(_ p: LandingPlay) -> JSONValue {
        ["run": .bool(p.run), "stretch": .bool(p.stretch), "mood": p.mood.map(number) ?? .null, "water": .int(p.water),
         "steps": .int(p.steps),
         "clock": ["since": p.clock.since.map { number(($0.timeIntervalSince1970 * 1000).rounded()) } ?? .null,
                   "sessions": .array(p.clock.sessions.map(JSONValue.int))]]
    }

    // MARK: The tests

    @Test func itsNames() throws {
        let f = try Self.fixture()
        #expect(f["keys"] == .array(LandingPlayRules.keys.map(JSONValue.string)))
        #expect(f["clockHeadStart"] == .int(LandingPlayRules.clockHeadStart))
    }

    /// At each of the bench's visits: what a press has to work with, the
    /// model's own tiles while nothing is pressed and the clock is stopped,
    /// and the board with the clock running, as it opens and 64 s on.
    @Test func asItOpens() throws {
        let f = try Self.fixture()
        let t0 = Self.date(f["t0"])
        let opens = try #require(f["opens"]?.arrayValue).compactMap(\.objectValue)
        #expect(opens.count == 4)
        for (open, now) in zip(opens, LandingTests.moments) {
            let label = jsString(open["label"])
            let m = Self.screen(now)
            #expect(ISOTime.string(m.moment) == open["moment"]?.stringValue, "\(label)")
            let before = m
            #expect(Self.json(LandingPlayRules.room(m)) == open["room"], "\(label)")
            let play = LandingPlayRules.start(t0)
            #expect(Self.json(play) == open["start"], "\(label)")
            var stopped = play
            stopped.clock = .init(since: nil)
            let still = Self.played(m, stopped, t0)
            #expect(Self.json(still) == open["still"], "\(label)")
            #expect(still.tiles.map(\.model) == m.tiles.map(\.model) && still.challenge == m.challenge, "\(label)")
            #expect(Self.json(Self.played(m, play, t0)) == open["open"], "\(label)")
            #expect(Self.json(Self.played(m, play, t0.addingTimeInterval(64))) == open["later"], "\(label)")
            #expect(LandingPlayRules.clockSeconds(play, now: t0) == LandingPlayRules.clockHeadStart)
            #expect(LandingPlayRules.clockSeconds(play, now: t0.addingTimeInterval(-3600)) == 0)
            #expect(m == before, "the sample is not changed")
        }
    }

    /// The bench's script of presses, and then several held at once: after
    /// each, the presses, what was said, and the whole board.
    @Test func eachPressOfTheScript() throws {
        let f = try Self.fixture()
        let t0 = Self.date(f["t0"])
        let m = Self.screen(LandingTests.moments[0])
        var play = LandingPlayRules.start(t0)
        let steps = try #require(f["steps"]?.arrayValue).compactMap(\.objectValue)
        #expect(steps.count == 28)
        for (i, step) in steps.enumerated() {
            let key = jsString(step["key"]), at = t0.addingTimeInterval(jsNumber(step["after"]) / 1000)
            let r = LandingPlayRules.pressed(m, play, key, now: at, cal: Self.cal, locale: Self.locale, viewer: Self.viewer)
            #expect((r.play == play) == step["same"]?.boolValue, "step \(i), \(key)")
            play = r.play
            #expect(r.said == step["said"]?.stringValue, "step \(i), \(key)")
            #expect(Self.json(play) == step["play"], "step \(i), \(key)")
            let board = Self.json(Self.played(m, play, at))
            #expect(board == step["board"], "step \(i), \(key)")
            if board != step["board"] {
                let mine = board.objectValue?["tiles"]?.arrayValue ?? [], theirs = step["board"]?.objectValue?["tiles"]?.arrayValue ?? []
                for (a, b) in zip(mine, theirs) where a != b { Issue.record("step \(i), \(key): \(a) is not \(b)") }
            }
        }
    }

    /// A board with no tiles has nothing to press, and no press changes it.
    @Test func nothingToPress() throws {
        let f = try Self.fixture()
        let empty = LandingScreen(moment: LandingTests.moments[0],
                                  sample: LandingSample.buildWeek(LandingTests.moments[0], cal: Self.cal), tiles: [],
                                  challenge: LandingModel.challenge(Self.locale))
        let none = LandingPlayRules.room(empty)
        #expect(Self.json(none) == f["emptyRoom"] && none == LandingPlayRoom())
        let start = LandingPlayRules.start(Self.date(f["t0"]))
        for key in LandingPlayRules.keys + ["weight", "garden", ""] {
            #expect(LandingPlayRules.press(start, key, room: none, now: Self.date(f["t0"])) == start, "\(key)")
        }
    }

    @Test func theStandingsWithTonightsRun() throws {
        let f = try Self.fixture()
        let cases = try #require(f["challenges"]?.arrayValue).compactMap(\.objectValue)
        #expect(cases.count == 4)
        let on = LandingPlay(run: true, clock: .init(since: nil))
        for c in cases {
            let run = jsNumber(c["run"])
            #expect(Self.json(LandingPlayRules.challenge(on, room: LandingPlayRoom(run: run), locale: Self.locale)) == c["challenge"], "\(run)")
        }
        let off = LandingPlay(clock: .init(since: nil))
        #expect(LandingPlayRules.challenge(off, room: LandingPlayRoom(run: 5.9), locale: Self.locale) == LandingModel.challenge(Self.locale))
    }
}
