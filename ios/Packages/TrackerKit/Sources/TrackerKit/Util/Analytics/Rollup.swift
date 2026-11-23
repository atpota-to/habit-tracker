// The rollup expression engine of utils/analytics.js (04 §2.8.3):
// `parseRollupExpr` and `evalRollup`, and dataset.js#astVars.
//
// A dataset's rollup is arithmetic over its field keys (`reps * weight`).
// The grammar is a whitelist: field keys, numbers, `+ - * /`, brackets and
// a sign in front. The text is cut into tokens and built into a tree, and
// the tree is worked out over a row's numbers. Nothing here runs text as
// code, on any input.
//
//   expr   := term (('+' | '-') term)*        left to right
//   term   := factor (('*' | '/') factor)*    left to right
//   factor := '-' factor | '+' factor | '(' expr ')' | number | field key
//
// The JS parser is recursive descent, and its evaluator recursive. Here the
// parser, the evaluator and everything else that walks a tree keep their own
// stack instead of the thread's, and give the same tree, the same error and
// the same number for every expression: a rollup comes from a record, a
// thread of an iPhone has 512 KB of stack (00 §6.4 pitfall 43), and neither
// `((((…` nor a sum of five hundred fields may end the app. (Measured in a
// debug build: the recursive evaluator took more than 256 KB for a tree 512
// deep.)

/// A parsed rollup expression.
///
/// `==` and `hash(into:)` are written out below, and not synthesized: the
/// synthesized ones walk the tree by recursion.
public indirect enum RollupAST: Sendable, Hashable {
    /// A number written in the expression.
    case num(Double)
    /// A field key, read from the row.
    case variable(String)
    /// `-x`.
    case neg(RollupAST)
    /// `left op right`, the op one of `+ - * /`.
    case op(Character, RollupAST, RollupAST)

    /// The same tree: the same nodes in the same places. Numbers compare
    /// as doubles do (a NaN equals nothing, and no parsed tree holds one).
    public static func == (a: RollupAST, b: RollupAST) -> Bool {
        var pairs = [(a, b)]
        while let pair = pairs.popLast() {
            switch pair {
            case (.num(let x), .num(let y)):
                if x != y { return false }
            case (.variable(let x), .variable(let y)):
                if x != y { return false }
            case (.neg(let x), .neg(let y)):
                pairs.append((x, y))
            case (.op(let op, let left, let right), .op(let otherOp, let otherLeft, let otherRight)):
                if op != otherOp { return false }
                pairs.append((right, otherRight))
                pairs.append((left, otherLeft))
            default:
                return false
            }
        }
        return true
    }

    public func hash(into hasher: inout Hasher) {
        var nodes = [self]
        while let node = nodes.popLast() {
            switch node {
            case .num(let value):
                hasher.combine(0)
                hasher.combine(value)
            case .variable(let name):
                hasher.combine(1)
                hasher.combine(name)
            case .neg(let operand):
                hasher.combine(2)
                nodes.append(operand)
            case .op(let op, let left, let right):
                hasher.combine(3)
                hasher.combine(op)
                nodes.append(right)
                nodes.append(left)
            }
        }
    }
}

/// Why an expression did not parse. `message` is the JS error's message,
/// character for character: the rollup editor shows it.
public struct RollupParseError: Error, Sendable, Equatable, CustomStringConvertible {
    public let message: String

    public init(message: String) {
        self.message = message
    }

    public var description: String { message }

    /// What V8 says when the JS parser runs out of stack. Here it is thrown
    /// for a tree deeper than `Rollup.maxDepth`.
    public static let tooDeep = RollupParseError(message: "Maximum call stack size exceeded")
}

public enum Rollup {
    /// The deepest tree `parse` builds. An expression of the 512 bytes the
    /// lexicon allows cannot nest deeper (511 signs and a number), so every
    /// expression a valid record holds parses as it does on the web.
    ///
    /// Nothing in this file walks a tree by recursion, but a tree is freed
    /// by it, and a caller may walk one that way: this many levels are few
    /// enough for both (freeing one took under 64 KB of stack).
    public static let maxDepth = 512

    /// `parseRollupExpr`: the tree of an expression.
    ///
    /// When `fieldKeys` is not empty, a name that is not among them is an
    /// error. Throws a `RollupParseError` with the JS message:
    /// `Unexpected end of expression` (also for an empty expression),
    /// `Invalid number "1."`, `Unexpected character "$"`, `Expected ")"`,
    /// `Unknown field "foo"`, `Unexpected token`, `Unexpected trailing input`.
    ///
    /// Two things differ from the JS, both past what a record can hold. A
    /// tree deeper than `maxDepth` is `RollupParseError.tooDeep`, where the
    /// JS parses until V8's stack runs out, with that message. And the JS
    /// names a character outside the Basic Multilingual Plane by the first
    /// half of its surrogate pair, which a Swift `String` cannot hold: the
    /// message here names the whole character.
    public static func parse(_ expr: String, fieldKeys: [String] = []) throws(RollupParseError) -> RollupAST {
        var parser = Parser(tokens: try tokenize(expr), fieldKeys: fieldKeys)
        return try parser.run()
    }

    /// `evalRollup`: the tree worked out over a row's real values.
    ///
    /// A field the row lacks reads 0, and so does one that is not finite.
    /// Dividing by zero gives 0, and any operation whose result is not
    /// finite gives 0, so a chart never draws NaN. A number written in the
    /// expression is given as it is: one too large for a double is an
    /// infinity when it is the whole expression (`-` in front keeps it).
    public static func eval(_ ast: RollupAST?, _ values: [String: Double]) -> Double {
        guard let ast else { return 0 }
        // The JS recursion, kept on a stack of our own: a node is visited,
        // and what to do with its operands' results waits under them.
        var steps: [EvalStep] = [.visit(ast)]
        var results: [Double] = []
        while let step = steps.popLast() {
            switch step {
            case .visit(.num(let value)):
                results.append(value)
            case .visit(.variable(let name)):
                let value = values[name] ?? .nan
                results.append(value.isFinite ? value : 0)
            case .visit(.neg(let operand)):
                steps.append(.negate)
                steps.append(.visit(operand))
            case .visit(.op(let op, let left, let right)):
                steps.append(.apply(op))
                steps.append(.visit(right))
                steps.append(.visit(left))
            case .negate:
                results.append(-results.removeLast())
            case .apply(let op):
                let b = results.removeLast()
                let a = results.removeLast()
                let result: Double
                switch op {
                case "+": result = a + b
                case "-": result = a - b
                case "*": result = a * b
                case "/": result = b == 0 ? 0 : a / b
                default: result = 0
                }
                results.append(result.isFinite ? result : 0)
            }
        }
        return results[0]
    }

    private enum EvalStep {
        case visit(RollupAST)
        case negate
        case apply(Character)
    }

    /// dataset.js#astVars: every field key the tree reads, each once, in
    /// the order first met (left before right).
    public static func vars(_ ast: RollupAST?) -> [String] {
        var out: [String] = []
        var nodes = ast.map { [$0] } ?? []
        while let node = nodes.popLast() {
            switch node {
            case .num:
                break
            case .variable(let name):
                if !out.contains(where: { JSText.utf8Equal($0, name) }) { out.append(name) }
            case .neg(let operand):
                nodes.append(operand)
            case .op(_, let left, let right):
                nodes.append(right)
                nodes.append(left)
            }
        }
        return out
    }

    // MARK: - Tokens

    private enum Token {
        case open
        case close
        case op(Character)
        case num(Double)
        case id(String)
    }

    /// `tokenizeRollup`. The JS walks UTF-16 code units; every character it
    /// accepts is ASCII, so walking scalars finds the same tokens.
    private static func tokenize(_ expr: String) throws(RollupParseError) -> [Token] {
        let scalars = Array(expr.unicodeScalars)
        var tokens: [Token] = []
        var i = 0
        while i < scalars.count {
            let c = scalars[i]
            switch c {
            case " ", "\t", "\n", "\r":
                i += 1
            case "(":
                tokens.append(.open)
                i += 1
            case ")":
                tokens.append(.close)
                i += 1
            case "+", "-", "*", "/":
                tokens.append(.op(Character(c)))
                i += 1
            case "0"..."9", ".":
                var j = i + 1
                while j < scalars.count, isDigit(scalars[j]) || scalars[j] == "." { j += 1 }
                let run = scalars[i..<j]
                let text = string(run)
                // /^\d*\.?\d+$/ over a run of digits and points: one point at most, and a digit last.
                guard run.count(where: { $0 == "." }) <= 1, run.last != "." else {
                    throw RollupParseError(message: "Invalid number \"\(text)\"")
                }
                // parseFloat of such a run is the number the run spells.
                tokens.append(.num(jsStringToNumber(text)))
                i = j
            case "A"..."Z", "a"..."z", "_":
                var j = i + 1
                while j < scalars.count, isIdPart(scalars[j]) { j += 1 }
                tokens.append(.id(string(scalars[i..<j])))
                i = j
            default:
                throw RollupParseError(message: "Unexpected character \"\(string(scalars[i...i]))\"")
            }
        }
        return tokens
    }

    private static func isDigit(_ c: Unicode.Scalar) -> Bool {
        c >= "0" && c <= "9"
    }

    private static func isIdPart(_ c: Unicode.Scalar) -> Bool {
        isDigit(c) || (c >= "A" && c <= "Z") || (c >= "a" && c <= "z") || c == "_"
    }

    private static func string(_ scalars: ArraySlice<Unicode.Scalar>) -> String {
        var view = String.UnicodeScalarView()
        view.append(contentsOf: scalars)
        return String(view)
    }

    // MARK: - The parser

    /// The JS parser's three functions as one loop. Where the JS is inside
    /// `parseFactor`, the loop wants an operand; where the JS has a factor
    /// and looks for `* /`, then `+ -`, then `)`, the loop wants an
    /// operator. What the JS keeps in its call stack (a bracket still
    /// open, a sign in front, the left side of an operator) is in `pending`.
    private struct Parser {
        let tokens: [Token]
        let fieldKeys: [String]

        private enum Pending {
            case paren
            case neg
            case binary(Character)
        }

        private var pending: [Pending] = []
        /// The trees built so far, each with its depth.
        private var built: [(ast: RollupAST, depth: Int)] = []
        /// How many brackets are open.
        private var open = 0

        init(tokens: [Token], fieldKeys: [String]) {
            self.tokens = tokens
            self.fieldKeys = fieldKeys
        }

        mutating func run() throws(RollupParseError) -> RollupAST {
            var position = 0
            var wantsOperand = true
            while true {
                let token = position < tokens.count ? tokens[position] : nil
                if wantsOperand {
                    // parseFactor
                    switch token {
                    case nil:
                        throw RollupParseError(message: "Unexpected end of expression")
                    case .op("-")?:
                        pending.append(.neg)
                    case .op("+")?:
                        break
                    case .open?:
                        pending.append(.paren)
                        open += 1
                    case .num(let value)?:
                        built.append((.num(value), 1))
                        try endFactor()
                        wantsOperand = false
                    case .id(let name)?:
                        if !fieldKeys.isEmpty, !fieldKeys.contains(where: { JSText.utf8Equal($0, name) }) {
                            throw RollupParseError(message: "Unknown field \"\(name)\"")
                        }
                        built.append((.variable(name), 1))
                        try endFactor()
                        wantsOperand = false
                    default:
                        throw RollupParseError(message: "Unexpected token")
                    }
                } else {
                    switch token {
                    case .op(let op)? where op == "*" || op == "/":
                        // parseTerm's loop: the term so far is the left side.
                        try reduce(throughAdditive: false)
                        pending.append(.binary(op))
                        wantsOperand = true
                    case .op(let op)?:
                        // parseExpr's loop.
                        try reduce(throughAdditive: true)
                        pending.append(.binary(op))
                        wantsOperand = true
                    case .close? where open > 0:
                        try reduce(throughAdditive: true)
                        pending.removeLast()                     // its bracket
                        open -= 1
                        try endFactor()
                    case nil where open == 0:
                        try reduce(throughAdditive: true)
                        return built[0].ast
                    default:
                        // The expression has ended. Inside a bracket the JS wants `)` next;
                        // at the top it wants nothing more.
                        throw RollupParseError(message: open > 0 ? "Expected \")\"" : "Unexpected trailing input")
                    }
                }
                position += 1
            }
        }

        /// A factor is complete: the signs written in front of it apply now.
        private mutating func endFactor() throws(RollupParseError) {
            while case .neg? = pending.last {
                pending.removeLast()
                let operand = built.removeLast()
                try push(.neg(operand.ast), depth: operand.depth + 1)
            }
        }

        /// Builds the operators waiting on top: `* /` only, or `+ -` as
        /// well. Stops at an open bracket.
        private mutating func reduce(throughAdditive: Bool) throws(RollupParseError) {
            while case .binary(let op)? = pending.last, throughAdditive || op == "*" || op == "/" {
                pending.removeLast()
                let right = built.removeLast()
                let left = built.removeLast()
                try push(.op(op, left.ast, right.ast), depth: max(left.depth, right.depth) + 1)
            }
        }

        private mutating func push(_ ast: RollupAST, depth: Int) throws(RollupParseError) {
            guard depth <= Rollup.maxDepth else { throw RollupParseError.tooDeep }
            built.append((ast, depth))
        }
    }
}
