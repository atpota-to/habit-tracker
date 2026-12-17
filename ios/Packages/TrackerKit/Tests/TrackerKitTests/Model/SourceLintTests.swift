// The `.none` lint (docs/ios/port/01-model.md §4.5, C-117;
// 00-conventions.md §4.6). Two enums have a case named `none`
// (`GameResultMode.none`, `GoalChoice.none`); comparing an optional of them
// with `.none` silently means `Optional.none`. 01 §4.5's grep,
// `[!=]= \.none|case \.none?`, runs here over every `.swift` file under the
// package's `Sources/` (all three targets), found through the C-51 walk-up
// from `#filePath`; a hit outside a `//` comment fails. 23 §2.2's CI step
// runs the same grep over the app targets.

import Foundation
import Testing
@testable import TrackerKit

@Suite(.enabled(if: LexiconSet.insideRepo(), "outside a repo checkout: no Sources/ to read"))
struct SourceLintTests {
    /// 01 §4.5's pattern, as the grep spells it.
    static let pattern = #"[!=]= \.none|case \.none?"#

    /// True when `line`'s code (the text before a `//` comment) matches the pattern.
    static func flags(_ line: Substring, _ regex: Regex<AnyRegexOutput>) -> Bool {
        codePart(line).contains(regex)
    }

    /// The text before the first `//` outside a string literal.
    static func codePart(_ line: Substring) -> Substring {
        var inString = false
        var escaped = false
        var previousSlash = false
        for index in line.indices {
            let c = line[index]
            if inString {
                if escaped {
                    escaped = false
                } else if c == "\\" {
                    escaped = true
                } else if c == "\"" {
                    inString = false
                }
                continue
            }
            if c == "\"" {
                inString = true
                previousSlash = false
            } else if c == "/" {
                if previousSlash { return line[line.startIndex ..< line.index(before: index)] }
                previousSlash = true
            } else {
                previousSlash = false
            }
        }
        return line
    }

    /// `<repo>/ios/Packages/TrackerKit/Sources` through C-51's walk-up (the
    /// first ancestor holding both `lexicons/` and `ios/`).
    static func sourcesDirectory(_ filePath: String = #filePath) -> URL? {
        let manager = FileManager.default
        func isDirectory(_ url: URL) -> Bool {
            var dir: ObjCBool = false
            return manager.fileExists(atPath: url.path, isDirectory: &dir) && dir.boolValue
        }
        guard let root = LexiconSet.ancestors(of: filePath).first(where: {
            isDirectory($0.appendingPathComponent("lexicons")) && isDirectory($0.appendingPathComponent("ios"))
        }) else { return nil }
        let sources = root.appendingPathComponent("ios/Packages/TrackerKit/Sources")
        return isDirectory(sources) ? sources : nil
    }

    @Test func noOptionalComparedWithNone() throws {
        let regex = try Regex(Self.pattern)
        let sources = try #require(Self.sourcesDirectory(), "no ios/Packages/TrackerKit/Sources above \(#filePath)")
        let enumerator = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
        var files: [URL] = []
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            files.append(url)
        }
        #expect(files.contains { $0.lastPathComponent == "Enums.swift" })
        var hits: [String] = []
        for url in files.sorted(by: { $0.path < $1.path }) {
            let text = try String(contentsOf: url, encoding: .utf8)
            for (number, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated()
            where Self.flags(line, regex) {
                hits.append("\(url.path.dropFirst(sources.path.count + 1)):\(number + 1): \(line)")
            }
        }
        #expect(hits.isEmpty,
                "compare the non-optional value, or spell the enum (01 §4.5):\n\(hits.joined(separator: "\n"))")
    }

    @Test func theRuleOnSampleLines() throws {
        let regex = try Regex(Self.pattern)
        let flagged: [Substring] = [
            "if tracker.value.resultMode == .none {",
            "    guard choice != .none else { return }",
            "case .none: break",
            "case .none?: break",
            #"let url = "https://example.com"; if mode == .none { }"#,
            #"let s = "a \"//\" b"; if mode != .none { }"#,
        ]
        let passed: [Substring] = [
            "// `Optional.none`: `mode == .none` is true for an absent key",
            "    /// mode == .none",
            "let a = b // == .none",
            "if tracker.value.effectiveResultMode == GameResultMode.none {",
            "if mode == nil {",
            "let none = choices.first == .some(.none)",
        ]
        for line in flagged { #expect(Self.flags(line, regex), "\(line)") }
        for line in passed { #expect(!Self.flags(line, regex), "\(line)") }
    }
}
