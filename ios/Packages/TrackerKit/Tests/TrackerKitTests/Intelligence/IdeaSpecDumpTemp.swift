// Temporary: writes random shapes' lines and records for the JS to read.
import Foundation
import Testing
@testable import TrackerKit

@Suite struct IdeaSpecDumpTemp {
    struct R { var a: UInt32
        mutating func next() -> Double { a = a &+ 0x6d2b79f5; var t = a; t = (t ^ (t >> 15)) &* (t | 1); t ^= t &+ ((t ^ (t >> 7)) &* (t | 61)); return Double(t ^ (t >> 14)) / 4294967296 }
        mutating func int(_ n: Int) -> Int { Int(next() * Double(n)) }
        mutating func pick<T>(_ x: [T]) -> T { x[int(x.count)] }
    }
    @Test func dump() throws {
        guard let out = ProcessInfo.processInfo.environment["IDEA_DUMP"] else { return }
        var r = R(a: 64)
        let cal = IdeaSpecTests.cal, now = IdeaSpecTests.now
        let words = ["Run", "drink water", "Pages: read", "goal: streak daily", "Weight — kg", "é", "日記", "None", "  ", "Rest - time", "Sun", "A\nb: c", "Feel (1-10)", "“Quoted”", "Mood!", "required", "Reps", "x"]
        let units = ["km", "", "glasses", "pages", "none", "hours", "min", "kg", "a very long unit indeed", "mi", "$", "(x)", "reps per set", "s", "%", "unit: km"]
        let figures: [Double] = [0, 1, 2.5, 8, 0.25, 0.125, 20, 10000, 3, -4, 1e12, 7, 2, .nan, 1.0 / 3, 150.75]
        let per = IdeaShape.Period.allCases
        var lines: [String] = []
        for _ in 0 ..< 60000 {
            let goal: IdeaShape.Goal? = switch r.int(7) {
            case 0: .streak(times: r.int(12) - 1, per: r.pick(per))
            case 1: .total(amount: r.pick(figures), per: r.pick(per))
            case 2: .average(amount: r.pick(figures), per: r.pick(per))
            case 3: .range(low: r.pick(figures), high: r.pick(figures))
            case 4: .limit(amount: r.pick(figures), per: r.pick(per))
            default: nil
            }
            let shape = IdeaShape(name: r.pick(words), kind: r.pick(IdeaShape.Kind.allCases), unit: r.pick(units), decimals: r.int(4) - 1,
                                  options: (0 ..< r.int(5)).map { _ in r.pick(words) },
                                  columns: (0 ..< r.int(4)).map { _ in .init(label: r.pick(words), type: r.pick(FieldType.allCases), unit: r.pick(units)) },
                                  rating: r.int(2) == 0 ? nil : .init(low: r.int(3), high: r.int(12)), goal: goal, question: r.pick(["How was it today?", "", "No"]))
            let system: UnitSystem = r.int(2) == 0 ? .metric : .imperial
            let text = IdeaSpec.text(shape, typed: "typed words")
            var row: JSONObject = ["text": .string(text), "system": .string(system.rawValue)]
            if let d = IdeaSpec.draft(shape, typed: "typed words", system: system, cal: cal) {
                row["prompt"] = .string(d.prompt)
                row["fields"] = .object(Drafts.buildFields(d, now: now, system: system, cal: cal))
                row["blocker"] = .string(TrackerForm.createBlocker(d, cal: cal))
            }
            lines.append(String(decoding: try JSONEncoder().encode(JSONValue.object(row)), as: UTF8.self))
        }
        try lines.joined(separator: "\n").write(toFile: out, atomically: true, encoding: .utf8)
    }
}
