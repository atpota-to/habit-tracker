// Rollup: the rollup expression engine of `src/utils/analytics.js`
// (`parseRollupExpr`, `evalRollup`) and `dataset.js#astVars`
// (docs/ios/port/04-utils-core.md §2.8.3, §3.4, vectors §5.10). The rows
// marked Node were computed by Node 22 from the web modules as they are
// (K2.2b's differential run, which compared about a million expressions).
// Error messages compare by code unit (`JSText.utf8Equal`): Swift's `==`
// would take "é" for "e\u{301}" and U+212A for "K".

import Foundation
import Testing
@testable import TrackerKit

@Suite struct RollupTests {
    // MARK: - Helpers

    static func num(_ v: Double) -> RollupAST { .num(v) }
    static func name(_ s: String) -> RollupAST { .variable(s) }
    static func neg(_ a: RollupAST) -> RollupAST { .neg(a) }
    static func op(_ c: Character, _ l: RollupAST, _ r: RollupAST) -> RollupAST { .op(c, l, r) }

    /// The tree, or the parse error's message.
    static func parsed(_ expr: String, _ keys: [String] = []) -> Result<RollupAST, RollupParseError> {
        Result { () throws(RollupParseError) in try Rollup.parse(expr, fieldKeys: keys) }
    }

    static func message(_ expr: String, _ keys: [String] = []) -> String? {
        if case .failure(let e) = parsed(expr, keys) { return e.message }
        return nil
    }

    static func expectError(_ expr: String, _ keys: [String], _ want: String, sourceLocation: SourceLocation = #_sourceLocation) {
        let got = message(expr, keys)
        #expect(got.map { JSText.utf8Equal($0, want) } == true, "parse(\(expr.debugDescription), \(keys)) threw \(got?.debugDescription ?? "nothing"), want \(want.debugDescription)", sourceLocation: sourceLocation)
    }

    static func tree(_ expr: String, _ keys: [String] = []) -> RollupAST? {
        try? parsed(expr, keys).get()
    }

    static func value(_ expr: String, _ values: [String: Double] = [:]) -> Double? {
        tree(expr).map { Rollup.eval($0, values) }
    }

    static func isNegativeZero(_ x: Double?) -> Bool { x == 0 && x?.sign == .minus }
    static func isPositiveZero(_ x: Double?) -> Bool { x == 0 && x?.sign == .plus }

    // MARK: - 04 §5.10

    @Test func specTrees() {
        #expect(Self.tree("reps * weight") == Self.op("*", Self.name("reps"), Self.name("weight")))
        #expect(Self.tree("-(reps + 2) / 2 - -3 * +.5") == Self.op(
            "-",
            Self.op("/", Self.neg(Self.op("+", Self.name("reps"), Self.num(2))), Self.num(2)),
            Self.op("*", Self.neg(Self.num(3)), Self.num(0.5))
        ))
        #expect(Self.tree("- -1") == Self.neg(Self.neg(Self.num(1))))
    }

    @Test func specValues() {
        #expect(Self.value("reps * weight", ["reps": 5, "weight": 80]) == 400)
        #expect(Self.value("-(reps + 2) / 2", ["reps": 5]) == -3.5)
        #expect(Self.value("a / b", ["a": 3, "b": 0]) == 0)
        #expect(Self.value("a / b + 1", ["a": 3]) == 1)
        #expect(Self.value("2 + 3 * 4 - 6 / 3") == 12)
        #expect(Self.value("(2 + 3) * (4 - 6) / 3") == -3.3333333333333335)
        #expect(Self.value("1 - 2 - 3") == -4)
        #expect(Self.value("8 / 2 / 2") == 2)
        #expect(Self.value(".5 + 1.25") == 1.75)
        // `x` with x `'7'`: the JS's `Number('7')`. Swift's values are numbers,
        // so the caller does that coercion (`jsNumber(string:)`).
        #expect(Self.value("x", ["x": jsNumber(string: "7")]) == 7)
        // A missing tree is 0.
        #expect(Rollup.eval(nil, [:]) == 0)
        #expect(Rollup.eval(nil, ["x": 4]) == 0)
    }

    @Test func specParseErrors() {
        let keys = ["reps", "weight"]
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
        for (expr, want) in rows { Self.expectError(expr, keys, want) }
    }

    /// 04 §2.8.3's notes: `.5` is valid, `1.` and `1..2` are not, `1e3` is
    /// `1` then the name `e3`, and a blank expression has nothing to read.
    @Test func grammarNotes() {
        #expect(Self.tree(".5") == Self.num(0.5))
        Self.expectError("1e3", [], "Unexpected trailing input")
        Self.expectError("   ", [], "Unexpected end of expression")
        Self.expectError("\t\n\r ", [], "Unexpected end of expression")
        #expect(Self.tree("-(reps + 2) / 2 - -3 * +.5") == Self.tree("((-(reps + 2)) / 2) - ((-3) * 0.5)"))
    }

    // MARK: - Tokens (Node)

    @Test func numberTokens() {
        #expect(Self.tree("007") == Self.num(7))
        #expect(Self.tree(".0") == Self.num(0))
        #expect(Self.tree("9007199254740993") == Self.num(9_007_199_254_740_992))
        #expect(Self.value("0.1+0.2") == 0.30000000000000004)
        #expect(Self.value("1 / 3 * 3") == 1)
        #expect(Self.tree("abc123") == Self.name("abc123"))
        let rows: [(String, String)] = [
            ("0.", "Invalid number \"0.\""), (".", "Invalid number \".\""), ("..", "Invalid number \"..\""),
            ("1.2.3", "Invalid number \"1.2.3\""), ("5.5.", "Invalid number \"5.5.\""),
            ("123abc", "Unexpected trailing input"), ("1_000", "Unexpected trailing input"),
            ("1E3", "Unexpected trailing input"), ("1,5", "Unexpected character \",\""),
        ]
        for (expr, want) in rows { Self.expectError(expr, [], want) }
    }

    /// Node: a literal past the double range is ∞, and stays so through a
    /// number or a sign (only an operator's result is made finite); one past
    /// the smallest denormal is 0.
    @Test func overLongLiterals() {
        let nines = String(repeating: "9", count: 309)
        #expect(Self.tree(nines) == Self.num(.infinity))
        #expect(Self.value(nines) == .infinity)
        #expect(Self.value("-" + nines) == -.infinity)
        #expect(Self.value("\(nines) - \(nines)") == 0)
        #expect(Self.value("\(nines) * 0") == 0)
        #expect(Self.value("\(nines) / 0") == 0)
        #expect(Self.value("0 / \(nines)") == 0)
        #expect(Self.value("\(nines) + 1") == 0)
        #expect(Self.value("0." + String(repeating: "0", count: 330) + "1") == 0)
        #expect(Self.value("0." + String(repeating: "0", count: 323) + "5") == .leastNonzeroMagnitude)
        let maxDouble = "179769313486231570814527423731704356798070567525844996598917476803157260780028538760589558632766878171540458953514382464234321326889464182768467546703537516986049910576551282076245490090389328944075868508455133942304583236903222948165808559332123348274797826204144723168738177180919299881250404026184124858368"
        #expect(Self.value(maxDouble) == .greatestFiniteMagnitude)
    }

    /// Node: blanks are space, tab, LF and CR only; every other character
    /// outside the grammar is named, one UTF-16 code unit at a time (a
    /// combining mark on its own, half an emoji as U+FFFD: the JS message
    /// holds a lone surrogate, which a Swift string can't).
    @Test func charactersOutsideTheGrammar() {
        let rows: [(String, String)] = [
            ("\u{0B}", "\u{0B}"), ("\u{0C}", "\u{0C}"), ("\u{A0}", "\u{A0}"), ("1\u{A0}+ 2", "\u{A0}"),
            ("\u{2028}", "\u{2028}"), ("\u{FEFF}", "\u{FEFF}"), ("\u{3000}", "\u{3000}"),
            ("\u{E9}", "\u{E9}"), ("e\u{301}", "\u{301}"), ("reps\u{301}", "\u{301}"), ("\u{212A}", "\u{212A}"),
            ("x\u{1F600}", "\u{FFFD}"), ("\u{1F600}x", "\u{FFFD}"), ("\u{661}+1", "\u{661}"), ("\u{967}", "\u{967}"),
            ("x$", "$"), ("#", "#"), ("^", "^"), ("%", "%"), ("=", "="), ("!", "!"), ("~", "~"), ("[", "["),
            ("\"", "\""), ("'", "'"), ("\\", "\\"), ("@", "@"), ("<", "<"), (";", ";"),
        ]
        for (expr, ch) in rows { Self.expectError(expr, [], "Unexpected character \"\(ch)\"") }
        #expect(Self.tree("x\r\n+\ty") == Self.op("+", Self.name("x"), Self.name("y")))
        #expect(Self.tree("(\nx\n)") == Self.name("x"))
    }

    // MARK: - Field keys (Node)

    /// The key check runs only on a non-empty list, and compares code units.
    @Test func fieldKeys() {
        #expect(Self.tree("x", []) == Self.name("x"))
        Self.expectError("x", [""], "Unknown field \"x\"")
        Self.expectError("K", ["\u{212A}"], "Unknown field \"K\"")
        #expect(Self.tree("K", ["K"]) == Self.name("K"))
        #expect(Self.tree("x", ["x", "x", "y"]) == Self.name("x"))
        #expect(Self.tree("reps + weight", ["reps", "weight"]) == Self.op("+", Self.name("reps"), Self.name("weight")))
        Self.expectError("constructor", ["reps"], "Unknown field \"constructor\"")
        #expect(Self.tree("constructor", ["constructor"]) == Self.name("constructor"))
    }

    /// The whole expression is tokenized first; then the first fault the
    /// descent meets wins.
    @Test func errorOrder() {
        let keys = ["reps", "weight"]
        let rows: [(String, String)] = [
            ("reps * $", "Unexpected character \"$\""), ("foo $", "Unexpected character \"$\""),
            ("1.. + foo", "Invalid number \"1..\""), ("foo +", "Unknown field \"foo\""),
            ("1 + foo)", "Unknown field \"foo\""), ("(foo", "Unknown field \"foo\""),
            ("x(y)", "Unknown field \"x\""), ("(x)y", "Unknown field \"x\""), ("x 1", "Unknown field \"x\""),
            ("reps reps", "Unexpected trailing input"),
        ]
        for (expr, want) in rows { Self.expectError(expr, keys, want) }
    }

    // MARK: - Grammar (Node)

    @Test func precedenceAndAssociativity() {
        let (x, y) = (Self.name("x"), Self.name("y"))
        #expect(Self.tree("1 - 2 - 3") == Self.op("-", Self.op("-", Self.num(1), Self.num(2)), Self.num(3)))
        #expect(Self.tree("8 / 2 / 2") == Self.op("/", Self.op("/", Self.num(8), Self.num(2)), Self.num(2)))
        #expect(Self.tree("2 * 3 + 4 * 5") == Self.op("+", Self.op("*", Self.num(2), Self.num(3)), Self.op("*", Self.num(4), Self.num(5))))
        #expect(Self.tree("2 - 3 * 4 / 5 + 6") == Self.op(
            "+", Self.op("-", Self.num(2), Self.op("/", Self.op("*", Self.num(3), Self.num(4)), Self.num(5))), Self.num(6)
        ))
        #expect(Self.tree("+-+-1") == Self.neg(Self.neg(Self.num(1))))
        #expect(Self.tree("-+-+x") == Self.neg(Self.neg(x)))
        #expect(Self.tree("--1") == Self.neg(Self.neg(Self.num(1))))
        #expect(Self.tree("-(-(-(2)))") == Self.neg(Self.neg(Self.neg(Self.num(2)))))
        #expect(Self.tree("1 - -1") == Self.op("-", Self.num(1), Self.neg(Self.num(1))))
        #expect(Self.tree("(((x)))+(((y)))") == Self.op("+", x, y))
        #expect(Self.tree("x * (y + (reps - (weight / (sets))))") == Self.op(
            "*", x, Self.op("+", y, Self.op("-", Self.name("reps"), Self.op("/", Self.name("weight"), Self.name("sets"))))
        ))
        let values: [String: Double] = ["x": 2, "y": 3, "reps": 5, "weight": 80, "sets": 4]
        let rows: [(String, Double)] = [
            ("2 * 3 + 4 * 5", 26), ("2 - 3 * 4 / 5 + 6", 5.6), ("-+-+x", 2), ("-(-(-(2)))", -2), ("1 - -1", 2),
            ("x * y + x - reps", 3), ("(((x)))+(((y)))", 5), ("x * (y + (reps - (weight / (sets))))", -24),
        ]
        for (expr, want) in rows { #expect(Self.value(expr, values) == want, "\(expr)") }
    }

    @Test func grammarErrors() {
        let keys = ["reps", "weight"]
        let rows: [(String, String)] = [
            ("*1", "Unexpected token"), ("/1", "Unexpected token"), ("1 * * 2", "Unexpected token"),
            ("1 ** 2", "Unexpected token"), ("1 // 2", "Unexpected token"), (")", "Unexpected token"),
            (")(", "Unexpected token"), ("( )", "Unexpected token"), ("1 + * 2", "Unexpected token"),
            ("1*", "Unexpected end of expression"), ("+", "Unexpected end of expression"),
            ("-", "Unexpected end of expression"), ("((1)", "Expected \")\""), ("(1 2)", "Expected \")\""),
            ("(1))", "Unexpected trailing input"), ("(1)(2)", "Unexpected trailing input"),
            ("1(2)", "Unexpected trailing input"),
        ]
        for (expr, want) in rows { Self.expectError(expr, keys, want) }
    }

    /// Node (verify-K2.2b): signs bind to one factor, runs of signs nest, and
    /// `Infinity` and `NaN` are names like any other (missing, so 0).
    @Test func signsAndNames() {
        let (x, y) = (Self.name("x"), Self.name("y"))
        #expect(Self.tree("-x*-y") == Self.op("*", Self.neg(x), Self.neg(y)))
        #expect(Self.tree("x+++y") == Self.op("+", x, y))
        #expect(Self.tree("x---y") == Self.op("-", x, Self.neg(Self.neg(y))))
        #expect(Self.value("-x*-y", ["x": 2, "y": 3]) == 6)
        #expect(Self.value("x---y", ["x": 5, "y": 2]) == 3)
        #expect(Self.value("a-(b-(c-d))", ["a": 1, "b": 2, "c": 3, "d": 4]) == -2)
        #expect(Self.value("a/b/c/d", ["a": 1, "b": 2, "c": 4, "d": 8]) == 0.015625)
        #expect(Self.tree("Infinity") == Self.name("Infinity"))
        #expect(Self.value("Infinity") == 0)
        #expect(Self.value("NaN + 1") == 1)
        #expect(Self.isPositiveZero(Self.value("-x", ["x": -0.0])))
    }

    /// Node (verify-K2.2b): a literal is read correctly rounded, ties to
    /// even, and the arithmetic is the double's.
    @Test func literalRounding() {
        // 2^1024 - 2^970, halfway between the largest double and 2^1024: ∞.
        let half = "179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792"
        #expect(Self.value(half) == .infinity)
        #expect(Self.value(String(half.dropLast()) + "1") == .greatestFiniteMagnitude)
        let zeros = "0." + String(repeating: "0", count: 323)
        #expect(Self.value(zeros + "24703282292062327") == 0)
        #expect(Self.value(zeros + "24703282292062328") == .leastNonzeroMagnitude)
        #expect(Self.value("2.675 * 100") == 267.5)
        #expect(Self.value("4.35 * 100") == 434.99999999999994)
        #expect(Self.value("1.0000000000000002 - 1") == 2.220446049250313e-16)
        #expect(Self.value("9007199254740993 - 9007199254740992") == 0)
    }

    // MARK: - Evaluation (Node)

    /// -0 stays -0 through a number, a sign or an operator; a division by
    /// 0 or -0 is +0.
    @Test func signedZeros() {
        #expect(Self.tree("-0") == Self.neg(Self.num(0)))
        #expect(Self.isNegativeZero(Self.value("-0")))
        #expect(Self.isNegativeZero(Self.value("-(0)")))
        #expect(Self.isNegativeZero(Self.value("0 * -1")))
        #expect(Self.isNegativeZero(Self.value("-0 + -0")))
        #expect(Self.isNegativeZero(Self.value("-0 - 0")))
        #expect(Self.isPositiveZero(Self.value("0 - 0")))
        #expect(Self.isPositiveZero(Self.value("1 / -0")))
        #expect(Self.isNegativeZero(Self.value("-x", ["x": 0])))
        #expect(Self.isPositiveZero(Self.value("x / y", ["x": 7, "y": -0.0])))
        #expect(Self.isPositiveZero(Self.value("x / 0", ["x": 7])))
    }

    /// A name that is missing, NaN or ±∞ reads 0; an operator result past
    /// the range is 0; a denormal is kept.
    @Test func nonFiniteValues() {
        #expect(Self.value("x", ["x": .nan]) == 0)
        #expect(Self.value("x", ["x": .infinity]) == 0)
        #expect(Self.value("x * 2", ["x": -.infinity]) == 0)
        #expect(Self.value("x * y", ["x": 1e308, "y": 10]) == 0)
        #expect(Self.value("x + x", ["x": 1e308]) == 0)
        #expect(Self.value("x - y", ["x": 1e308, "y": -1e308]) == 0)
        #expect(Self.value("x", ["x": .leastNonzeroMagnitude]) == .leastNonzeroMagnitude)
        #expect(Self.value("-x", ["x": .leastNonzeroMagnitude]) == -.leastNonzeroMagnitude)
        #expect(Self.value("x / y", ["x": 1e10, "y": 1e-300]) == 0)
        #expect(Self.value("y", ["x": 3]) == 0)
    }

    /// Names read the values' own keys, by code unit: no prototype (C-179),
    /// and U+212A is not "K". A key `__proto__` is a value like any other;
    /// the web's `rollupSeries` loses one, because assigning `__proto__` on
    /// a plain object sets nothing.
    @Test func valuesByOwnKey() {
        #expect(Self.value("K", ["\u{212A}": 5]) == 0)
        #expect(Self.value("K", ["K": 5]) == 5)
        #expect(Self.value("constructor") == 0)
        #expect(Self.value("toString + 1") == 1)
        #expect(Self.value("constructor * 2", ["constructor": 4]) == 8)
        #expect(Self.value("__proto__", ["__proto__": 5]) == 5)
    }

    /// An operator the parser never makes (a hand-built tree) is 0, the JS's
    /// `default: r = 0`.
    @Test func unknownOperator() {
        #expect(Rollup.eval(Self.op("%", Self.num(7), Self.num(2)), [:]) == 0)
        #expect(Rollup.eval(Self.neg(Self.op("^", Self.num(7), Self.num(2))), [:]) == 0)
    }

    // MARK: - vars (dataset.astVars)

    @Test func varsInFirstAppearanceOrder() {
        #expect(Rollup.vars(Self.tree("x * y + x - reps")) == ["x", "y", "reps"])
        #expect(Rollup.vars(Self.tree("reps * weight")) == ["reps", "weight"])
        #expect(Rollup.vars(Self.tree("-(weight) / -reps + weight")) == ["weight", "reps"])
        #expect(Rollup.vars(Self.tree("1 + 2")) == [])
        #expect(Rollup.vars(nil) == [])
        // Told apart by code unit (a hand-built tree: the parser reads ASCII names only).
        let twins = Rollup.vars(Self.op("+", Self.name("K"), Self.op("*", Self.name("\u{212A}"), Self.name("K"))))
        #expect(twins.count == 2 && JSText.utf8Equal(twins[0], "K") && JSText.utf8Equal(twins[1], "\u{212A}"))
    }

    // MARK: - Depth (Swift only)

    /// Every 512-byte expression parses, the deepest included; past
    /// `maxDepth` (nesting or tree depth) the parse refuses with V8's
    /// out-of-stack words, where the JS would go on (or, for an unclosed
    /// run, say "Unexpected end of expression").
    @Test func depthGuard() throws {
        #expect(Rollup.maxDepth == 512)
        let deepest: [String] = [
            String(repeating: "-", count: 511) + "x",
            String(repeating: "+", count: 511) + "x",
            String(repeating: "(", count: 255) + "x" + String(repeating: ")", count: 255),
            String(repeating: "-(", count: 170) + "x" + String(repeating: ")", count: 170),
            Array(repeating: "x", count: 256).joined(separator: "+"),
            Array(repeating: "x", count: 512).joined(separator: "+"),
            String(repeating: "(", count: 511) + "x" + String(repeating: ")", count: 511),
        ]
        for expr in deepest {
            let ast = try #require(Self.tree(expr), "\(expr.prefix(12))… (\(expr.count))")
            #expect(Rollup.vars(ast) == ["x"])
            #expect(Rollup.eval(ast, ["x": 1]) != 0)
            #expect(ast == Self.tree(expr))
        }
        #expect(Self.value(String(repeating: "-", count: 511) + "x", ["x": 2]) == -2)
        #expect(Self.value(Array(repeating: "x", count: 512).joined(separator: "+"), ["x": 2]) == 1024)
        let past: [String] = [
            String(repeating: "-", count: 512) + "x",
            String(repeating: "+", count: 512) + "x",
            String(repeating: "(", count: 512) + "x" + String(repeating: ")", count: 512),
            Array(repeating: "x", count: 513).joined(separator: "+"),
            Array(repeating: "2", count: 513).joined(separator: "*"),
            String(repeating: "x+(", count: 512) + "x" + String(repeating: ")", count: 512),
            String(repeating: "(", count: 600),
            String(repeating: "-", count: 600),
            String(repeating: "(", count: 100_000) + "x" + String(repeating: ")", count: 100_000),
            Array(repeating: "x", count: 100_000).joined(separator: "+"),
        ]
        for expr in past { Self.expectError(expr, [], Rollup.tooDeepMessage) }
        #expect(Rollup.tooDeepMessage == "Maximum call stack size exceeded")
    }

    /// Node (verify-K2.2b): at 512 bytes, the lexicon's bound, every input
    /// gives the JS's message, never the cap's. 512 openers reach a 513th
    /// `parseFactor` with nothing left: the end of input, as in the JS.
    @Test func inputsAtTheBound() {
        let rows: [(String, String)] = [
            (String(repeating: "(", count: 512), "Unexpected end of expression"),
            (String(repeating: "-", count: 512), "Unexpected end of expression"),
            (String(repeating: "+", count: 512), "Unexpected end of expression"),
            (String(repeating: "(-+", count: 170) + "(-", "Unexpected end of expression"),
            (String(repeating: "-(", count: 256), "Unexpected end of expression"),
            (String(repeating: "(", count: 511) + "x", "Expected \")\""),
            (String(repeating: "(", count: 511) + ")", "Unexpected token"),
            (String(repeating: "-", count: 511) + ")", "Unexpected token"),
            (String(repeating: "+", count: 511) + ")", "Unexpected token"),
        ]
        for (expr, want) in rows {
            #expect(expr.utf8.count == 512)
            Self.expectError(expr, [], want)
        }
        #expect(Self.tree(String(repeating: "+", count: 511) + "x") == Self.name("x"))
        // Past the bound the cap still wins over what follows.
        Self.expectError(String(repeating: "(", count: 513), [], Rollup.tooDeepMessage)
        Self.expectError(String(repeating: "-", count: 512) + "x)", [], Rollup.tooDeepMessage)
    }

    // MARK: - Trees are values

    @Test func treesAreHashableValues() {
        let a = Self.tree("reps * weight + 1")
        let b = Self.tree(" reps*weight+1 ")
        #expect(a != nil && a == b)
        #expect(Set([a, b, Self.tree("reps * (weight + 1)")]).count == 2)
        #expect(RollupParseError(message: "Unexpected token") == RollupParseError(message: "Unexpected token"))
    }
}
