// GlyphName: the names alone (docs/ios/port/05-utils-trackers.md §3.3, §4.2
// step 1; `trackerGlyph.js#TRACKER_GLYPHS`). The functions that pick one, and
// their vectors (§5.6), come with the rest of the file.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TrackerGlyphTests {
    @Test func theNamesInTheJSOrder() {
        #expect(GlyphName.allCases.map(\.rawValue) == [
            "run", "water", "mood", "stretch", "strength", "garden", "book", "meditate", "weight", "sleep",
            "trophy", "yesNo", "count", "amount", "rating", "time", "notes", "form", "project", "film", "plug",
        ])
    }

    /// Every glyph the web gave a preset (the exporter's `glyph`) is one of them.
    @Test func everyPresetsGlyphIsAName() throws {
        let fixture = try TrackerJSON.decode(Fixtures.data("preset-fields-london-2026-10-18T2020.json"))
        var names: [String] = []
        func walk(_ v: JSONValue) {
            if let glyph = v.objectValue?["glyph"]?.stringValue { names.append(glyph) }
            v.objectValue?.values.forEach(walk)
            v.arrayValue?.forEach(walk)
        }
        walk(fixture)
        #expect(names.count > 70)
        #expect(names.filter { GlyphName(rawValue: $0) == nil } == [])
        #expect(names.contains("film"))
    }
}
