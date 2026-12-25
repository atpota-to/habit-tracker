// What the app names and the system draws: a symbol or an emoji it doesn't have
// shows as nothing, or as a box, and nothing else says so
// (docs/ios/port/00-conventions.md C-54, 21-appintents-siri.md §14).

import CoreText
import Testing
import TrackerKit
import UIKit

@testable import Tracker

struct SystemGlyphTests {
    /// Every SF Symbol named by hand: Siri's, the Shortcuts', the widgets' and
    /// the controls' (`ConceptIconTests` has the app's own).
    @Test(.enabled(if: SourceFiles.isHere)) func everySymbolIsThere() throws {
        let named = /(?:systemName|systemImage|systemImageName): "([^"\\]+)"|(?:case .*|default): "([a-z0-9]+(?:\.[a-z0-9]+)*)"$/
        var symbols: Set<String> = []
        for folder in ["Tracker", "TrackerWidgets", "TrackerGlance", "Packages/TrackerKit/Sources/TrackerIntents"] {
            for (path, _, code) in try SourceFiles.lines(under: folder, inRelease: true) {
                for match in code.matches(of: named) {
                    // A branch on its own names a symbol only in the entities' own table.
                    if let name = match.1 ?? (path.hasSuffix("Entities/TrackerEntity.swift") ? match.2 : nil) { symbols.insert(String(name)) }
                }
            }
        }
        #expect(symbols.isSuperset(of: ["figure.rower", "stopwatch", "sun.horizon", "checklist", "record.circle"]), "\(symbols.sorted())")
        #expect(symbols.filter { UIImage(systemName: $0) == nil } == [])
    }

    /// Every emoji the picker can offer is one picture, not a box and not two
    /// side by side.
    @Test func everyEmojiIsDrawn() {
        let font = CTFontCreateWithName("AppleColorEmoji" as CFString, 20, nil)
        let undrawn = EmojiCatalog.all.map(\.emoji).filter { emoji in
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: emoji, attributes: [.font: font]))
            let glyphs = (CTLineGetGlyphRuns(line) as? [CTRun] ?? []).flatMap { run in
                [CGGlyph](unsafeUninitializedCapacity: CTRunGetGlyphCount(run)) { buffer, count in
                    CTRunGetGlyphs(run, CFRange(), buffer.baseAddress!)
                    count = CTRunGetGlyphCount(run)
                }
            }
            return glyphs.count != 1 || glyphs[0] == 0
        }
        #expect(undrawn == [])
    }
}
