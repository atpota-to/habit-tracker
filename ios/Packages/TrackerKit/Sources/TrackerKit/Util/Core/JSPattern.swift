// A JS regular expression without the `u` flag, run by NSRegularExpression
// (docs/ios/port/05-utils-trackers.md §2.0.3). ICU reads the same letters
// differently, so the pattern is rewritten first: `\w`, `\d` and `\b` are
// ASCII, `\s` is JS whitespace, `.` stops at JS's four line ends, `$` is the
// very end, and `i` folds A to Z only. Write a pattern exactly as the JS has
// it, with only what those need (no lookbehind, no named groups).
//
// Offsets are UTF-16, as in JS.

import Foundation

struct JSPattern: Sendable {
    private let regex: NSRegularExpression

    /// A pattern is a constant of the app, so one that can't be read is a
    /// mistake in it.
    init(_ pattern: String, ignoringCase: Bool = false) {
        do {
            regex = try NSRegularExpression(pattern: Self.icu(pattern, ignoringCase: ignoringCase))
        } catch {
            preconditionFailure("/\(pattern)/: \(error)")
        }
    }

    /// `text.match(…)`'s answer.
    struct Match {
        /// Where it is, in UTF-16 units.
        let range: Range<Int>
        let groups: [String?]

        /// `m[i]`: the whole match at 0; nil for a group that took no part.
        subscript(i: Int) -> String? { groups[i] }
    }

    /// `text.match(/…/)`.
    func firstMatch(in text: String) -> Match? {
        regex.firstMatch(in: text, range: Self.whole(text)).map { Self.match($0, in: NSString(string: text)) }
    }

    /// `text.matchAll(/…/g)`'s answers.
    func allMatches(in text: String) -> [Match] {
        let whole = NSString(string: text)
        return regex.matches(in: text, range: Self.whole(text)).map { Self.match($0, in: whole) }
    }

    /// `/…/.test(text)`.
    func matches(_ text: String) -> Bool {
        regex.firstMatch(in: text, range: Self.whole(text)) != nil
    }

    /// `text.replace(/…/g, …)`.
    func replacing(in text: String, with word: (Match) -> String) -> String {
        let whole = NSString(string: text)
        var out = "", at = 0
        for result in regex.matches(in: text, range: Self.whole(text)) {
            let match = Self.match(result, in: whole)
            out += whole.substring(with: NSRange(location: at, length: match.range.lowerBound - at)) + word(match)
            at = match.range.upperBound
        }
        return out + whole.substring(from: at)
    }

    private static func whole(_ text: String) -> NSRange { NSRange(location: 0, length: text.utf16.count) }

    private static func match(_ result: NSTextCheckingResult, in text: NSString) -> Match {
        Match(range: result.range.location ..< result.range.location + result.range.length, groups: (0 ..< result.numberOfRanges).map {
            let range = result.range(at: $0)
            return range.location == NSNotFound ? nil : text.substring(with: range)
        })
    }

    // MARK: The rewriting

    /// `JSText.isWhitespace`, as a class's contents.
    private static let space = #"\u0009-\u000D\u0020\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\uFEFF"#
    private static let word = "A-Za-z0-9_"

    static func icu(_ pattern: String, ignoringCase: Bool) -> String {
        var out = "", inClass = false
        var rest = Array(pattern.unicodeScalars)[...]
        while let c = rest.popFirst() {
            switch c {
            case "\\":
                let escaped = rest.popFirst() ?? "\\"
                switch escaped {
                case "s": out += inClass ? space : "[\(space)]"
                case "S": out += "[^\(space)]"
                case "w": out += inClass ? word : "[\(word)]"
                case "W": out += "[^\(word)]"
                case "d": out += inClass ? "0-9" : "[0-9]"
                case "D": out += "[^0-9]"
                case "b": out += "(?:(?<![\(word)])(?=[\(word)])|(?<=[\(word)])(?![\(word)]))"
                default: out += "\\\(escaped)"
                }
            case "[" where !inClass:
                inClass = true
                out += "["
            case "[": out += #"\["#
            case "]" where inClass:
                inClass = false
                out += "]"
            case "." where !inClass: out += #"[^\n\r\u2028\u2029]"#
            case "$" where !inClass: out += #"\z"#
            case _ where ignoringCase && isLetter(c):
                if inClass, rest.first == "-", let last = rest.dropFirst().first, isLetter(last) {
                    rest = rest.dropFirst(2)
                    out += "\(c)-\(last)\(flipped(c))-\(flipped(last))"
                } else {
                    out += inClass ? "\(c)\(flipped(c))" : "[\(c)\(flipped(c))]"
                }
            default: out.unicodeScalars.append(c)
            }
        }
        return out
    }

    private static func isLetter(_ c: Unicode.Scalar) -> Bool { ("a" ... "z").contains(c) || ("A" ... "Z").contains(c) }
    private static func flipped(_ c: Unicode.Scalar) -> Unicode.Scalar { Unicode.Scalar(UInt8(c.value) ^ 0x20) }
}
