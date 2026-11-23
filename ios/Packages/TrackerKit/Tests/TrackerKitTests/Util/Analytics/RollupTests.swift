import Foundation
import Testing
import TrackerKit

private typealias F = JSAnalyticsFixture

/// The rollup engine (04 §2.8.3): the rows of 04 §5.10, then every row of
/// `js-analytics-rollup.json`, which holds what the web's own
/// `parseRollupExpr` and `evalRollup` answered.
@Suite struct RollupTests {
    private static let keys = ["reps", "weight"]

    private static func message(_ expr: String, keys: [String] = []) -> String? {
        do throws(RollupParseError) {
            _ = try Rollup.parse(expr, fieldKeys: keys)
            return nil
        } catch {
            return error.message
        }
    }

    /// A tree as `js-analytics-rollup.json` writes one: in the order it is
    /// read, `n:<number>`, `v:<name>`, `~` before its operand, an operator
    /// before its two sides. Not by recursion: a tree may be 512 deep, and
    /// a test thread on an Apple platform has 512 KB of stack.
    static func line(_ ast: RollupAST) -> String {
        var out: [String] = []
        var stack = [ast]
        while let node = stack.popLast() {
            switch node {
            case .num(let value):
                out.append("n:" + JSAnalyticsFixture.spelled(value))
            case .variable(let name):
                out.append("v:" + name)
            case .neg(let operand):
                out.append("~")
                stack.append(operand)
            case .op(let op, let left, let right):
                out.append(String(op))
                stack.append(right)
                stack.append(left)
            }
        }
        return out.joined(separator: " ")
    }

    // MARK: - 04 §5.10

    @Test func parsesAProduct() throws {
        #expect(try Rollup.parse("reps * weight") == .op("*", .variable("reps"), .variable("weight")))
        #expect(try Rollup.parse("reps * weight", fieldKeys: Self.keys) == .op("*", .variable("reps"), .variable("weight")))
    }

    @Test func precedenceAndSigns() throws {
        let want = RollupAST.op("-", .op("/", .neg(.op("+", .variable("reps"), .num(2))), .num(2)), .op("*", .neg(.num(3)), .num(0.5)))
        #expect(try Rollup.parse("-(reps + 2) / 2 - -3 * +.5") == want)
        #expect(try Rollup.parse("- -1") == .neg(.neg(.num(1))))
    }

    @Test func evaluates() throws {
        let rows: [(String, [String: Double], Double)] = [
            ("reps * weight", ["reps": 5, "weight": 80], 400),
            ("-(reps + 2) / 2", ["reps": 5], -3.5),
            ("a / b", ["a": 3, "b": 0], 0),
            ("a / b + 1", ["a": 3], 1),
            ("2 + 3 * 4 - 6 / 3", [:], 12),
            ("(2 + 3) * (4 - 6) / 3", [:], -3.3333333333333335),
            ("1 - 2 - 3", [:], -4),
            ("8 / 2 / 2", [:], 2),
            (".5 + 1.25", [:], 1.75),
            ("x", ["x": 7], 7),
        ]
        for (expr, values, want) in rows {
            #expect(Rollup.eval(try Rollup.parse(expr), values) == want, "\(expr)")
        }
    }

    @Test func parseErrorsCarryTheJSMessage() {
        let rows: [(String, String)] = [
            ("reps *", "Unexpected end of expression"),
            ("", "Unexpected end of expression"),
            ("1..2", "Invalid number \"1..2\""),
            ("1.", "Invalid number \"1.\""),
            ("a $ b", "Unexpected character \"$\""),
            ("(1 + 2", "Expected \")\""),
            ("1 + 2)", "Unexpected trailing input"),
            ("foo", "Unknown field \"foo\""),
            ("1 2", "Unexpected trailing input"),
            ("()", "Unexpected token"),
        ]
        for (expr, want) in rows {
            #expect(Self.message(expr, keys: Self.keys) == want, "\(expr)")
        }
    }

    // MARK: - 04 §2.8.3

    @Test func numbers() throws {
        #expect(try Rollup.parse(".5") == .num(0.5))
        #expect(try Rollup.parse("007") == .num(7))
        #expect(try Rollup.parse("12345.6789") == .num(12345.6789))
        // `1e3` is the number 1, then the name e3.
        #expect(Self.message("1e3") == "Unexpected trailing input")
        #expect(Self.message("1.") == "Invalid number \"1.\"")
        #expect(Self.message(".") == "Invalid number \".\"")
        #expect(Self.message("1.2.3") == "Invalid number \"1.2.3\"")
        // A number too large for a double is an infinity, as parseFloat gives.
        #expect(try Rollup.parse("1" + String(repeating: "0", count: 400)) == .num(.infinity))
    }

    @Test func onlyTheWhitelistParses() {
        // Nothing here is ever run: each is refused as text.
        let rows: [(String, String)] = [
            ("constructor.constructor('return 1')()", "Invalid number \".\""),
            ("reps; weight", "Unexpected character \";\""),
            ("reps ** 2", "Unexpected token"),
            ("reps % 2", "Unexpected character \"%\""),
            ("Math.max(reps, 2)", "Invalid number \".\""),
            ("reps > 2 ? 1 : 0", "Unexpected character \">\""),
            ("`${reps}`", "Unexpected character \"`\""),
            ("reps\u{00A0}* 2", "Unexpected character \"\u{00A0}\""),
            ("٣", "Unexpected character \"٣\""),
        ]
        for (expr, want) in rows { #expect(Self.message(expr) == want, "\(expr)") }
        // A name is a name, whatever it spells: it reads the row's field, or 0.
        #expect(Rollup.eval(try? Rollup.parse("constructor + __proto__ + toString"), [:]) == 0)
    }

    @Test func aCharacterOutsideTheBMPIsNamedWhole() {
        // The JS names the first half of its surrogate pair, which no String holds.
        #expect(Self.message("a 😀 b") == "Unexpected character \"😀\"")
    }

    @Test func unknownFieldsOnlyWhenKeysAreGiven() throws {
        #expect(try Rollup.parse("foo") == .variable("foo"))
        #expect(Self.message("foo", keys: ["reps"]) == "Unknown field \"foo\"")
        #expect(Self.message("Reps", keys: ["reps"]) == "Unknown field \"Reps\"")
        // The first unknown name, in the order read.
        #expect(Self.message("reps + foo * bar", keys: Self.keys) == "Unknown field \"foo\"")
        // The whole text is cut into tokens first, so a bad character is found before a bad name.
        #expect(Self.message("foo + $", keys: Self.keys) == "Unexpected character \"$\"")
    }

    @Test func evalHoldsItsNumbers() throws {
        #expect(Rollup.eval(nil, ["a": 1]) == 0)
        #expect(Rollup.eval(.variable("a"), [:]) == 0)
        #expect(Rollup.eval(.variable("a"), ["a": .nan]) == 0)
        #expect(Rollup.eval(.variable("a"), ["a": .infinity]) == 0)
        #expect(Rollup.eval(.op("/", .num(1), .num(0)), [:]) == 0)
        #expect(Rollup.eval(.op("/", .num(1), .neg(.num(0))), [:]) == 0)
        #expect(Rollup.eval(.op("*", .variable("a"), .variable("a")), ["a": 1e200]) == 0)        // overflows: 0
        #expect(Rollup.eval(.op("^", .num(2), .num(3)), [:]) == 0)                               // no such operator
        // A number written in the expression is given as it is.
        #expect(Rollup.eval(.num(.infinity), [:]) == .infinity)
        #expect(Rollup.eval(.neg(.num(.infinity)), [:]) == -.infinity)
        #expect(Rollup.eval(.op("+", .num(.infinity), .num(1)), [:]) == 0)
        // -0 stays -0, as in JS.
        #expect(Rollup.eval(.neg(.num(0)), [:]).sign == .minus)
        #expect(Rollup.eval(try Rollup.parse("0.1 + 0.2"), [:]) == 0.30000000000000004)
    }

    @Test func varsInOrderEachOnce() throws {
        #expect(Rollup.vars(nil).isEmpty)
        #expect(Rollup.vars(try Rollup.parse("1 + 2")).isEmpty)
        #expect(Rollup.vars(try Rollup.parse("reps * weight")) == ["reps", "weight"])
        #expect(Rollup.vars(try Rollup.parse("-(b + a) * b / (c - a) + b")) == ["b", "a", "c"])
    }

    // MARK: - Depth

    @Test func aTreeMayBeAsDeepAsARecordAllows() throws {
        // 511 signs and a number: the deepest tree 512 bytes can spell.
        let deepest = String(repeating: "-", count: 511) + "1"
        #expect(Rollup.eval(try Rollup.parse(deepest), [:]) == -1)
        #expect(Self.message("-" + deepest) == RollupParseError.tooDeep.message)
        #expect(RollupParseError.tooDeep.message == "Maximum call stack size exceeded")

        // The same limit for a chain of operators.
        let sum = Array(repeating: "a", count: 512).joined(separator: "+")
        #expect(Rollup.eval(try Rollup.parse(sum), ["a": 1]) == 512)
        #expect(Self.message(sum + "+a") == RollupParseError.tooDeep.message)

        // Brackets and plus signs add no depth.
        let wrapped = String(repeating: "(", count: 5000) + String(repeating: "+", count: 5000) + "x" + String(repeating: ")", count: 5000)
        #expect(try Rollup.parse(wrapped) == .variable("x"))
    }

    /// Every thread of an iPhone but the main one has 512 KB of stack
    /// (00 §6.4 pitfall 43). An expression comes from a record, so no text
    /// may use more stack than that, whatever it nests. Run on half of it,
    /// so the caller has its share: an evaluator that recursed took more
    /// than this for the deepest tree.
    @Test func noExpressionOverflowsAnIPhoneThread() throws {
        let outcome = try onThread(stackKilobytes: iPhoneThreadStackKilobytes / 2) { () -> [String] in
            var out: [String] = []
            // A hundred thousand brackets, open and shut, and left open.
            let open = String(repeating: "(", count: 100_000)
            out.append((try? Rollup.parse(open + "1" + String(repeating: ")", count: 100_000))) == .num(1) ? "ok" : "wrong")
            out.append(Self.message(open + "1") ?? "parsed")
            out.append(Self.message(String(repeating: "-", count: 100_000) + "1") ?? "parsed")
            out.append(Self.message(Array(repeating: "1", count: 100_000).joined(separator: "*")) ?? "parsed")
            // The deepest tree there is, parsed, worked out, read, compared and hashed.
            for expr in [String(repeating: "-", count: 511) + "x", Array(repeating: "x", count: 512).joined(separator: "-"),
                         String(repeating: "(x-", count: 511) + "x" + String(repeating: ")", count: 511)] {
                guard let ast = try? Rollup.parse(expr), let again = try? Rollup.parse(expr) else {
                    out.append("did not parse")
                    continue
                }
                var hasher = Hasher()
                ast.hash(into: &hasher)
                _ = hasher.finalize()
                out.append("\(Rollup.eval(ast, ["x": 1])) \(Rollup.vars(ast)) \(ast == again)")
            }
            return out
        }
        #expect(outcome == [
            "ok", "Expected \")\"", "Maximum call stack size exceeded", "Maximum call stack size exceeded",
            "-1.0 [\"x\"] true", "-510.0 [\"x\"] true", "0.0 [\"x\"] true",
        ])
    }

    // MARK: - The web's own answers

    @Test func everyFixtureRow() throws {
        let fixture = try JSAnalyticsFixture.load("js-analytics-rollup")
        var m = Mismatches()
        var trees: [RollupAST?] = []
        var errors = 0
        for row in try JSAnalyticsFixture.rows(fixture["parse"]) {
            let expr = try F.string(row["expr"])
            let keys = try F.list(row["keys"]).compactMap(\.stringValue)
            let name = "parse(\(expr.prefix(60).debugDescription), \(keys))"
            do throws(RollupParseError) {
                let ast = try Rollup.parse(expr, fieldKeys: keys)
                trees.append(ast)
                m.checkText(Self.line(ast), row["ast"]?.stringValue, name)
                if row["ast"] == nil { m.checkText(nil, row["error"]?.stringValue, "\(name) parsed, and the JS threw") }
            } catch {
                trees.append(nil)
                errors += 1
                m.checkText(error.message, row["error"]?.stringValue, name)
            }
        }
        for row in try JSAnalyticsFixture.rows(fixture["eval"]) {
            let at = try F.int(row["at"])
            var values: [String: Double] = [:]
            for (key, value) in try F.object(row["values"]) { values[key] = try JSAnalyticsFixture.num(value) }
            guard let ast = trees[at] else {
                m.check("did not parse", "parsed", "eval of parse row \(at)")
                continue
            }
            m.checkNumber(Rollup.eval(ast, values), try JSAnalyticsFixture.num(row["r"]), "eval(\(Self.line(ast).prefix(80)), \(values))")
        }
        m.report("the rollup engine")
        JSAnalyticsFixture.note("the rollup engine", m)
        #expect(m.checked > 1200 && errors > 200, "the rollup fixture has lost rows (\(m.checked) checked, \(errors) errors)")
    }
}
