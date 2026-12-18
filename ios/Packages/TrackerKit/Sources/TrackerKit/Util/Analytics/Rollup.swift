// The rollup expression engine of `src/utils/analytics.js`
// (`parseRollupExpr`, `evalRollup`) and `dataset.js#astVars`
// (docs/ios/port/04-utils-core.md §1.10, §2.8.3, §3.4, vectors §5.10).
// A form's totals (`#rollup.expr`, "reps * weight") are parsed by this one
// whitelisted parser and never run as code: field keys, numbers, `+ - * /`,
// brackets and unary signs, nothing else. Every input parses to the tree
// the JS builds, or fails with the JS's message (the rollup editor and
// 04's vectors read it).
//
// The tokenizer walks UTF-16 code units, as the JS indexes a string, so a
// combining mark after a letter is its own "Unexpected character". Names
// and keys compare by code unit (`JSText.utf8Equal`): Swift's `==` takes
// U+212A KELVIN SIGN for "K", JS `includes` doesn't.
//
// One guard the JS has no need of. The JS recurses until V8's stack runs
// out (a few thousand brackets or signs in Node 22, then a RangeError that
// every caller of the parser catches). Here a stack overflow is a crash,
// and a debug build's frames are large: a recursive port filled a 512 KB
// thread with 190 nested brackets. So the recursive descent runs on an
// explicit stack, one frame per JS call waiting, and the nesting and the
// tree's depth stop at `Rollup.maxDepth`, 512: the deepest a 512-byte
// `#rollup.expr` can reach ("-" 511 times, then a name), so every
// expression a record can hold gives the JS's tree or the JS's message
// (512 openers with nothing after them end the input before the cap).
// `eval`, `vars` and the tree's own `==`, hash and release recurse on that
// depth (at 512, a debug `eval` takes under 300 KB of stack, `vars` under
// 200 KB, `==` and hash under 170 KB; a release build under 64 KB each),
// and so will 04's and 08's walks over a tree.

import Foundation

/// A parsed rollup expression: the JS `{ type: 'num' | 'var' | 'neg' | 'op' }`
/// nodes. `op` holds one of `+ - * /`.
public indirect enum RollupAST: Sendable, Hashable {
    case num(Double)
    case variable(String)
    case neg(RollupAST)
    case op(Character, RollupAST, RollupAST)
}

/// Why an expression doesn't parse, in the JS's exact words (`err.message`).
public struct RollupParseError: Error, Sendable, Equatable {
    public let message: String
    public init(message: String) { self.message = message }
}

public enum Rollup {
    /// The deepest nesting and the deepest tree the parser builds. Nesting
    /// counts the JS's `parseFactor` calls open at once (each bracket or
    /// sign opens one, and the number or name inside is one more); a leaf
    /// is depth 1. Swift only: see the file's head.
    public static let maxDepth = 512

    /// The message past `maxDepth`: V8's when the JS parser runs out of
    /// stack, which every JS caller catches as it catches a parse error.
    public static let tooDeepMessage = "Maximum call stack size exceeded"

    /// `parseRollupExpr(expr, fieldKeys = [])`. Throws `RollupParseError` with
    /// `Unexpected end of expression` (an empty or blank expression too),
    /// `Invalid number "1."`, `Unexpected character "$"`, `Expected ")"`,
    /// `Unknown field "foo"` (only when `fieldKeys` is not empty),
    /// `Unexpected token` or `Unexpected trailing input`; the whole
    /// expression is tokenized first, so a bad character anywhere wins over
    /// a grammar error. The JS's last guard, `Empty expression`, can't fire
    /// (every path through `parseExpr` returns a node or throws), so it has
    /// no Swift twin. Past `maxDepth`, `tooDeepMessage`.
    public static func parse(_ expr: String, fieldKeys: [String] = []) throws(RollupParseError) -> RollupAST {
        var parser = RollupParser(tokens: try RollupParser.tokenize(expr), fieldKeys: fieldKeys)
        return try parser.parse()
    }

    /// `evalRollup(ast, values)`: a number is itself (an over-long literal
    /// stays ±∞, as in JS), a name its value when finite, else 0 (missing,
    /// NaN, ±∞), a sign negates (-0 stays -0), and an operator's result is
    /// 0 when not finite. Division by 0 (or -0) is 0. A nil tree is 0.
    public static func eval(_ ast: RollupAST?, _ values: [String: Double]) -> Double {
        guard let ast else { return 0 }
        switch ast {
        case .num(let value):
            return value
        case .variable(let name):
            let v = lookup(values, name)
            return v.isFinite ? v : 0
        case .neg(let operand):
            return -eval(operand, values)
        case .op(let op, let left, let right):
            let a = eval(left, values)
            let b = eval(right, values)
            let r: Double
            switch op {
            case "+": r = a + b
            case "-": r = a - b
            case "*": r = a * b
            case "/": r = b == 0 ? 0 : a / b
            default: r = 0
            }
            return r.isFinite ? r : 0
        }
    }

    /// `dataset.astVars(ast)`: every name the tree reads, once each, in the
    /// order they first appear (left before right). Names are told apart by
    /// code unit, as `includes` does.
    public static func vars(_ ast: RollupAST?) -> [String] {
        var out: [String] = []
        var seen = Set<[UInt8]>()
        func walk(_ node: RollupAST) {
            switch node {
            case .num: break
            case .variable(let name):
                if seen.insert(Array(name.utf8)).inserted { out.append(name) }
            case .neg(let operand):
                walk(operand)
            case .op(_, let left, let right):
                walk(left)
                walk(right)
            }
        }
        if let ast { walk(ast) }
        return out
    }

    /// `values[name]` read by code unit: a dictionary finds a key canonically
    /// equal to `name` (U+212A for "K"), which a JS object wouldn't. There is
    /// no prototype to read through (C-179), so a missing name is NaN.
    private static func lookup(_ values: [String: Double], _ name: String) -> Double {
        guard let i = values.index(forKey: name), JSText.utf8Equal(values[i].key, name) else { return .nan }
        return values[i].value
    }
}

/// One token of `tokenizeRollup`.
enum RollupToken: Sendable, Hashable {
    case open
    case close
    case op(Character)
    case num(Double)
    case id(String)
}

/// `parseRollupExpr`'s recursive descent with its call stack made explicit:
/// each `Frame` is a JS call waiting for the one it made to return.
struct RollupParser {
    let tokens: [RollupToken]
    let fieldKeys: [String]
    var pos = 0

    /// A node and its depth (a leaf is 1), so `maxDepth` is checked as the
    /// tree is built.
    struct Built {
        var ast: RollupAST
        var depth: Int
    }

    /// `left op`, waiting for its right operand.
    struct Pending {
        var left: Built
        var op: Character
    }

    /// A JS call that is waiting.
    enum Frame {
        /// `parseExpr`, waiting for a term: its first (nil), or the right
        /// operand of what it has so far.
        case expr(Pending?)
        /// `parseTerm`, waiting for a factor, the same way.
        case term(Pending?)
        /// `parseFactor` after a `-`: negates what comes back.
        case negate
        /// `parseFactor` after a `+`: passes it through.
        case plus
        /// `parseFactor` after a `(`: wants a `)` once its expression is back.
        case group
    }

    /// `tokenizeRollup(expr)`, over UTF-16 code units: blanks are space, tab,
    /// LF and CR only; a run of ASCII digits and dots must read
    /// `/^\d*\.?\d+$/` (at most one dot, a digit last); a name is
    /// `[A-Za-z_][A-Za-z0-9_]*`; anything else is an unexpected character
    /// (half of an astral character prints as U+FFFD, the one thing a Swift
    /// string holds where the JS message holds a lone surrogate).
    static func tokenize(_ expr: String) throws(RollupParseError) -> [RollupToken] {
        let s = Array(expr.utf16)
        var tokens: [RollupToken] = []
        var i = 0
        func isDigit(_ c: UInt16) -> Bool { c >= 0x30 && c <= 0x39 }
        func isIdStart(_ c: UInt16) -> Bool { (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || c == 0x5F }
        func isIdPart(_ c: UInt16) -> Bool { isIdStart(c) || isDigit(c) }
        while i < s.count {
            let c = s[i]
            switch c {
            case 0x20, 0x09, 0x0A, 0x0D:
                i += 1
            case 0x28:
                tokens.append(.open)
                i += 1
            case 0x29:
                tokens.append(.close)
                i += 1
            case 0x2B, 0x2D, 0x2A, 0x2F:
                tokens.append(.op(Character(Unicode.Scalar(UInt8(c)))))
                i += 1
            case _ where isDigit(c) || c == 0x2E:
                var j = i + 1
                while j < s.count, isDigit(s[j]) || s[j] == 0x2E { j += 1 }
                let run = s[i..<j]
                let num = String(decoding: run, as: UTF16.self)
                // `/^\d*\.?\d+$/` over a run of digits and dots: one dot at most, a digit last.
                guard run.count(where: { $0 == 0x2E }) <= 1, let last = run.last, isDigit(last) else {
                    throw RollupParseError(message: "Invalid number \"\(num)\"")
                }
                // `parseFloat` of such a run is `Number` of it (".5" is 0.5, "007" is 7,
                // 400 nines are ∞).
                tokens.append(.num(jsNumber(string: num)))
                i = j
            case _ where isIdStart(c):
                var j = i + 1
                while j < s.count, isIdPart(s[j]) { j += 1 }
                tokens.append(.id(String(decoding: s[i..<j], as: UTF16.self)))
                i = j
            default:
                throw RollupParseError(message: "Unexpected character \"\(String(decoding: [c], as: UTF16.self))\"")
            }
        }
        return tokens
    }

    var peek: RollupToken? { pos < tokens.count ? tokens[pos] : nil }

    /// The JS calls `parseExpr()`, then checks that nothing is left. The
    /// loop's head is `parseFactor`; a factor's value then returns up the
    /// frames, and a frame that calls again (`parseTerm` seeing `*`,
    /// `parseExpr` seeing `+`) pushes itself back and goes round.
    mutating func parse() throws(RollupParseError) -> RollupAST {
        // parseExpr → parseTerm → parseFactor
        var frames: [Frame] = [.expr(nil), .term(nil)]
        // `parseFactor` calls open, the JS's recursion through signs and brackets.
        var nesting = 0
        var value: Built
        factor: while true {
            // The end of input first: 512 bytes of openers ("(", "-", "+")
            // reach a 513th call with nothing left, and the JS says so.
            guard let tk = peek else { throw RollupParseError(message: "Unexpected end of expression") }
            nesting += 1
            if nesting > Rollup.maxDepth { throw RollupParseError(message: Rollup.tooDeepMessage) }
            switch tk {
            case .op("-"):
                pos += 1
                frames.append(.negate)
                continue factor
            case .op("+"):
                pos += 1
                frames.append(.plus)
                continue factor
            case .open:
                pos += 1
                // parseExpr → parseTerm → parseFactor
                frames.append(contentsOf: [.group, .expr(nil), .term(nil)])
                continue factor
            case .num(let n):
                pos += 1
                value = Built(ast: .num(n), depth: 1)
            case .id(let name):
                pos += 1
                if !fieldKeys.isEmpty, !fieldKeys.contains(where: { JSText.utf8Equal($0, name) }) {
                    throw RollupParseError(message: "Unknown field \"\(name)\"")
                }
                value = Built(ast: .variable(name), depth: 1)
            default:
                throw RollupParseError(message: "Unexpected token")
            }
            // This factor is back.
            nesting -= 1
            while let frame = frames.popLast() {
                switch frame {
                case .negate:
                    value = try Self.built(.neg(value.ast), depth: value.depth + 1)
                    nesting -= 1
                case .plus:
                    nesting -= 1
                case .group:
                    guard case .close? = peek else { throw RollupParseError(message: "Expected \")\"") }
                    pos += 1
                    nesting -= 1
                case .term(let pending):
                    let node = if let pending { try Self.join(pending, value) } else { value }
                    if case .op(let next)? = peek, next == "*" || next == "/" {
                        pos += 1
                        frames.append(.term(Pending(left: node, op: next)))
                        continue factor
                    }
                    value = node
                case .expr(let pending):
                    let node = if let pending { try Self.join(pending, value) } else { value }
                    if case .op(let next)? = peek, next == "+" || next == "-" {
                        pos += 1
                        frames.append(contentsOf: [.expr(Pending(left: node, op: next)), .term(nil)])
                        continue factor
                    }
                    value = node
                }
            }
            break
        }
        if pos != tokens.count { throw RollupParseError(message: "Unexpected trailing input") }
        return value.ast
    }

    static func join(_ pending: Pending, _ right: Built) throws(RollupParseError) -> Built {
        try built(.op(pending.op, pending.left.ast, right.ast), depth: max(pending.left.depth, right.depth) + 1)
    }

    static func built(_ ast: RollupAST, depth: Int) throws(RollupParseError) -> Built {
        if depth > Rollup.maxDepth { throw RollupParseError(message: Rollup.tooDeepMessage) }
        return Built(ast: ast, depth: depth)
    }
}
