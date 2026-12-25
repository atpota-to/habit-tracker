// The app's own source, for the tests that hold rules about it. `ios/` is found
// beside this file, so it is there only where the tests were built.

import Foundation
import Testing

nonisolated enum SourceFiles {
    static let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    static var isHere: Bool { FileManager.default.fileExists(atPath: root.appending(path: "Tracker").path) }

    static func has(_ folder: String) -> Bool { FileManager.default.fileExists(atPath: root.appending(path: folder).path) }

    /// Each line of code under a folder of `ios/`, without its comments. With
    /// `inRelease`, only what a Release build compiles: nothing in `#if DEBUG`.
    static func lines(under folder: String, inRelease: Bool = false) throws -> [(path: String, line: Int, code: String)] {
        let base = root.appending(path: folder)
        let files = try #require(FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" }
        #expect(!files.isEmpty)
        var found: [(path: String, line: Int, code: String)] = []
        for file in files {
            // One for each `#if` a line is in: is it DEBUG's own branch?
            var debug: [Bool] = []
            let lines = try String(contentsOf: file, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false)
            for (offset, line) in lines.enumerated() {
                let word = line.drop { $0 == " " }
                if word.hasPrefix("#if") {
                    debug.append(word == "#if DEBUG")
                } else if word.hasPrefix("#else"), !debug.isEmpty {
                    debug[debug.count - 1] = false
                } else if word.hasPrefix("#endif") {
                    _ = debug.popLast()
                }
                if word.hasPrefix("//") || inRelease && debug.contains(true) { continue }
                found.append((file.path, offset + 1, String(line)))
            }
        }
        return found
    }
}
