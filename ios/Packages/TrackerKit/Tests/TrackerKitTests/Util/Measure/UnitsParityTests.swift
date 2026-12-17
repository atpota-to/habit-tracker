// The units parity contracts (docs/ios/port/07-utils-units-metrics.md
// §2.1.11, vectors §5.1.12; check-units "parity"): the MCP server's copy of
// the factors and dimensions, the consumer's dimension set, sql/025's two
// backfill lists and the lexicons' knownValues all match `MeasureUnit` and
// `MeasureDimension`, so a native log stores what every other reader expects.
//
// Read in place with C-51's walk-up: outside a repo checkout (no ancestor
// holds `ios/`) the suite skips; with the checkout there but a file missing,
// it records an Issue.

import Foundation
import Testing
@testable import TrackerKit

@Suite(.enabled(if: LexiconSet.insideRepo(), "outside a repo checkout"))
struct UnitsParityTests {
    /// The first ancestor holding both `lexicons/` and `ios/`.
    static func repoRoot(_ filePath: String = #filePath) -> URL? {
        LexiconSet.ancestors(of: filePath).first {
            FileManager.default.fileExists(atPath: $0.appendingPathComponent("lexicons").path)
                && FileManager.default.fileExists(atPath: $0.appendingPathComponent("ios").path)
        }
    }

    /// A repo file's text, or nil with an Issue recorded.
    static func read(_ path: String, sourceLocation: SourceLocation = #_sourceLocation) -> String? {
        guard let root = repoRoot() else {
            Issue.record("an ancestor holds ios/ but none holds lexicons/ (C-51)", sourceLocation: sourceLocation)
            return nil
        }
        guard let data = FileManager.default.contents(atPath: root.appendingPathComponent(path).path) else {
            Issue.record("\(path) is missing", sourceLocation: sourceLocation)
            return nil
        }
        return String(decoding: data, as: UTF8.self)
    }

    static let dimensionIds = MeasureDimension.allCases.map(\.rawValue)

    /// `'a', 'b'` (or `"a", "b"`) to `["a", "b"]`.
    static func quotedList(_ text: Substring) -> [String] {
        text.split(separator: ",").map {
            String($0.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "'\"")))
        }
    }

    @Test func consumerDimensions() throws {
        guard let text = Self.read("jetstream-consumer/src/collections.js") else { return }
        let regex = try Regex(#"const DIMENSIONS = new Set\(\[([^\]]*)\]\)"#)
        let matches = text.matches(of: regex)
        #expect(matches.count == 1)
        guard let list = matches.first?.output[1].substring else { return }
        #expect(Self.quotedList(list).sorted() == Self.dimensionIds.sorted())
        #expect(Self.quotedList(list) == Self.dimensionIds, "in the JS key order")
    }

    @Test func sqlBackfills() throws {
        guard let text = Self.read("sql/025_units.sql") else { return }
        let regex = try Regex(#"IN \(('distance'[^)]*)\)"#)
        let matches = text.matches(of: regex)
        #expect(matches.count == 2)
        for match in matches {
            guard let list = match.output[1].substring else { continue }
            #expect(Self.quotedList(list).sorted() == Self.dimensionIds.sorted())
        }
    }

    @Test func mcpFactors() throws {
        guard let text = Self.read("mcp/src/units.js") else { return }
        let lin = try Regex(#"^\s*(?:'([^']+)'|([A-Za-z]+)):\s*lin\(([^)]*)\),\s*(?://.*)?$"#)
        var seen: [String] = []
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            guard let m = try lin.wholeMatch(in: line) else { continue }
            let id = String(m.output[1].substring ?? m.output[2].substring ?? "")
            let expr = String(m.output[3].substring ?? "")
            seen.append(id)
            let parts = expr.split(separator: "/").map { $0.trimmingCharacters(in: .whitespaces) }
            let numbers = parts.compactMap(Double.init)
            #expect(numbers.count == parts.count && (1...2).contains(parts.count), "\(id): \(expr)")
            let value = numbers.count == 2 ? numbers[0] / numbers[1] : numbers.first ?? .nan
            if id == "m/s" {
                #expect(value == 1)
            } else if let unit = MeasureUnit.named(id) {
                #expect(unit.factor?.bitPattern == value.bitPattern, "\(id): \(expr)")
            } else {
                Issue.record("mcp/src/units.js names \(id), no MeasureUnit")
            }
        }
        #expect(seen == ["km", "mi", "m", "yd", "ft", "cm", "in", "mm", "kg", "lb", "g", "oz", "ml", "L", "fl oz",
                         "°C", "km/h", "mph", "m/s"])
        #expect(text.contains("  '°F': (f) => ((f - 32) * 5) / 9,\n"))
        #expect(MeasureUnit.fahrenheit.toBase(212) == ((212.0 - 32) * 5) / 9)
        let kmh = expressionValue("1 / 3.6")
        #expect(MeasureUnit.kmh.factor == kmh)
    }

    func expressionValue(_ expr: String) -> Double {
        let parts = expr.split(separator: "/").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        return parts.count == 2 ? parts[0] / parts[1] : parts.first ?? .nan
    }

    @Test func mcpDimensions() throws {
        guard let text = Self.read("mcp/src/units.js") else { return }
        let row = try Regex(
            #"^\s*([a-z]+): \{ label: '([^']*)', base: '([^']*)', scale: (\d+), units: \[([^\]]*)\] \},?$"#)
        var seen: [String] = []
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            guard let m = try row.wholeMatch(in: line) else { continue }
            let id = String(m.output[1].substring ?? "")
            seen.append(id)
            guard let d = MeasureDimension.named(id) else {
                Issue.record("mcp/src/units.js names \(id), no MeasureDimension")
                continue
            }
            #expect(String(m.output[2].substring ?? "") == d.label, "\(id) label")
            #expect(String(m.output[3].substring ?? "") == d.base, "\(id) base")
            #expect(Int(m.output[4].substring ?? "") == d.scale, "\(id) scale")
            #expect(Self.quotedList(m.output[5].substring ?? "") == d.units.map(\.rawValue), "\(id) units")
        }
        #expect(seen == Self.dimensionIds)
    }

    @Test func lexiconKnownValues() throws {
        guard let set = try LexiconSet.load() else { return }
        var dimensions = 0, pins = 0, systems = 0
        func walk(_ v: JSONValue, _ path: String) {
            guard case .object(let o) = v else {
                if case .array(let a) = v { for (i, x) in a.enumerated() { walk(x, "\(path)[\(i)]") } }
                return
            }
            for (key, child) in o {
                if let known = child.objectValue?["knownValues"]?.arrayValue {
                    let values = known.compactMap(\.stringValue)
                    switch key {
                    case "dimension":
                        dimensions += 1
                        #expect(values == Self.dimensionIds, "\(path).\(key)")
                    case "unitOverride":
                        pins += 1
                        #expect(values == MeasureUnit.allCases.map(\.rawValue), "\(path).\(key)")
                        #expect(child.objectValue?["maxLength"] == 16, "\(path).\(key) maxLength")
                    case "units":
                        systems += 1
                        #expect(values == UnitSystem.allCases.map(\.rawValue), "\(path).\(key)")
                    default: break
                    }
                }
                walk(child, "\(path).\(key)")
            }
        }
        for (name, file) in set.files { walk(file.json, name) }
        #expect(dimensions == 6, "number main, dataset #field and #rollup, challenge #template, #field and #rollup")
        #expect(pins == 3, "number main, dataset #field, challenge #field")
        #expect(systems == 1, "preferences.units")
        #expect(dig(set.doc("preferences"), "defs", "main", "record", "properties", "units", "knownValues")
            == ["metric", "imperial"])
        #expect(MeasureUnit.allCases.allSatisfy { $0.rawValue.utf8.count <= 16 })
    }
}
