import Foundation
import Testing
import TrackerKit

/// Reads the `js-shell-*.json` fixtures: cases and what the web's own
/// nav.js, gate.js, pageTransition.js, syncWords.js, overlays.js,
/// keyboard.js, theme.js, authWords.js and pdsHosts.js answered for them,
/// written by `ios/Tools/trackerkit-data/shell.mjs` (Fixtures/README.md).
/// Not a suite; `PathsTests`, `PageTransitionTests`, `GatePhaseTests`,
/// `SyncWordsTests`, `OverlayQueueTests`, `KeyboardRulesTests`, `ThemeTests`
/// and `AuthWordsTests` run every row, with `Mismatches`.
enum JSShellFixture {
    /// The folder a larger run of the same exporter was written to, when the
    /// environment names one (`shell.mjs#build`). The committed files are a
    /// few hundred rows a function; this is how thousands are compared
    /// without committing them.
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_SHELL_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    static func load<T: Decodable>(_ name: String, as type: T.Type = T.self) throws -> T {
        guard let override else { return try JSCoreFixture.load(name) }
        let url = URL(fileURLWithPath: override).appendingPathComponent("\(name).json")
        return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }

    /// The account a row was read for: `{ did, handle }`, either key left
    /// out, or null for none.
    struct Me: Decodable {
        var did: String?
        var handle: String?

        var value: RouteParser.Me { RouteParser.Me(did: did, handle: handle) }
        var name: String { "{ did: \(did.map { "\"\($0)\"" } ?? "-"), handle: \(handle.map { "\"\($0)\"" } ?? "-") }" }
    }

    /// A string as a test names it in a failure: quoted and escaped, or
    /// `null`.
    static func show(_ text: String?) -> String {
        text.map { String(reflecting: $0) } ?? "null"
    }
}
