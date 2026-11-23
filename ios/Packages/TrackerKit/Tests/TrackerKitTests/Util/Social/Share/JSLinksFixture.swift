import Foundation
import Testing
import TrackerKit

/// Reads the `js-richtext-*.json` and `js-links-*.json` fixtures: cases and
/// what the web's own richtext.js, og.js, appLink.js, permalinks.js and
/// api/share.js answered for them, written by
/// `ios/Tools/trackerkit-data/links.mjs` (Fixtures/README.md). Not a suite;
/// `RichTextTests`, `OGTests` and `PermalinksTests` run every row, with
/// `Mismatches`.
enum JSLinksFixture {
    /// The folder a larger run of the same exporter was written to, when the
    /// environment names one (`links.mjs#build`). The committed files are a
    /// few hundred rows a function; this is how thousands are compared
    /// without committing them.
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_LINKS_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    static func load<T: Decodable>(_ name: String, as type: T.Type = T.self) throws -> T {
        guard let override else { return try JSCoreFixture.load(name) }
        let url = URL(fileURLWithPath: override).appendingPathComponent("\(name).json")
        return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }
}
