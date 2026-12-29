// The design system's rules about its own source (docs/ios/port/
// 10-design-system.md §2, §3.1), read from the files next to this one: a
// colour is written only in `Tokens/`, and a primitive knows nothing of the
// store, the services or the app round it. Skipped where the tests run without
// the source, as on a device.

import Foundation
import Testing

@Suite(.enabled(if: SourceFiles.isHere)) struct DesignSourceTests {
    /// `Color(red:…)`, a hex string and the rest: views name a token. A colour
    /// somebody picked, held in a variable, isn't written.
    @Test func coloursAreWrittenOnlyInTokens() throws {
        let literal = /(?:UI)?Color\((?:red|hue|white|hex: *["0]|displayP3Red|\.sRGB|\.displayP3|cgColor)|#colorLiteral|"#[0-9A-Fa-f]{3,8}"/
        for (path, line, code) in try SourceFiles.lines(under: "Tracker") where !path.contains("/DesignSystem/Tokens/") {
            #expect(code.firstMatch(of: literal) == nil, "\(path):\(line) writes a colour: \(code)")
        }
    }

    /// A bundled font is set through `.type(_:)`, which centres, scales and
    /// caps it; `.font(.system…)` is for the SF Symbols and the platform's own.
    @Test func fontsAreNamedOnlyInTokens() throws {
        for (path, line, code) in try SourceFiles.lines(under: "Tracker") where !path.contains("/DesignSystem/Tokens/") {
            #expect(!code.contains("Font.custom(") && !code.contains(".font(.custom("), "\(path):\(line): \(code)")
        }
    }

    /// 10 §2: presentational only.
    @Test func primitivesKnowNoStore() throws {
        let app = /\b(?:TrackerStore|SpaceStore|AtGroupStore|AuthStore|ToastCenter|OverlayCenter|AppRouter|AppContainer|HomeModel|FeedService|TrackerService)\b/.wordBoundaryKind(.simple)
        for (path, line, code) in try SourceFiles.lines(under: "Tracker/DesignSystem") {
            #expect(code.firstMatch(of: app) == nil, "\(path):\(line) reaches into the app: \(code)")
        }
    }

    /// 10 §5.5: a movement asks Reduce Motion first, a page's scroll and a row
    /// changing places among them. A fade of the colour alone is `.animation(_:value:)`'s.
    @Test func movementsAskReduceMotion() throws {
        for (path, line, code) in try SourceFiles.lines(under: "Tracker") where code.contains("withAnimation(") {
            #expect(code.contains("reduceMotion"), "\(path):\(line) moves whatever the setting: \(code)")
        }
    }

    /// 00 C-25: an app type with the name of one of TrackerKit's hides it from
    /// the whole app, silently.
    @Test func noTypeHasTheNameOfOneOfTrackerKits() throws {
        func names(under folder: String, _ declared: Regex<(Substring, Substring)>) throws -> [(name: String, place: String)] {
            try SourceFiles.lines(under: folder).compactMap { path, line, code in
                code.prefixMatch(of: declared).map { (String($0.1), "\(path):\(line)") }
            }
        }
        let kit = try names(
            under: "Packages/TrackerKit/Sources/TrackerKit",
            /(?:@\w+ )*public (?:\w+ )*(?:struct|class|enum|actor|protocol|typealias) (\w+)/)
        let app = try names(under: "Tracker", /(?:@\w+ )*(?:\w+ )*(?:struct|class|enum|actor|protocol|typealias) (\w+)/)
        let taken = Set(kit.map(\.name))
        #expect(taken.count > 500)
        for (name, place) in app { #expect(!taken.contains(name), "\(place) hides TrackerKit's \(name)") }
    }

    /// The sample account is a Debug build's: a preview over it outside
    /// `#if DEBUG` stops a Release build, which nothing builds by itself.
    @Test func theSampleAccountIsDebugs() throws {
        let sample = /(?:AppContainer|container: |appEnvironment\()\.preview\(/
        for (path, line, code) in try SourceFiles.lines(under: "Tracker", inRelease: true) {
            #expect(code.firstMatch(of: sample) == nil, "\(path):\(line) isn't in #if DEBUG: \(code)")
        }
    }
}
