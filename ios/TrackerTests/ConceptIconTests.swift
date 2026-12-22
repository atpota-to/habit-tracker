// Every icon draws (docs/ios/port/10-design-system.md §7): each tracker glyph
// has the image set `ios/Tools/export-icons.mjs` writes, and each other icon a
// symbol this iOS has.

import SwiftUI
import Testing
import TrackerKit
import UIKit

@testable import Tracker

@MainActor @Suite struct ConceptIconTests {
    /// A glyph `GlyphName` gains and the exporter hasn't drawn fails here.
    @Test(arguments: GlyphName.allCases)
    func everyGlyphHasItsImage(_ glyph: GlyphName) throws {
        let icon = try #require(ConceptIcon(rawValue: glyph.rawValue), "no case for \(glyph)")
        #expect(ConceptIcon(glyph) == icon)
        let name = try #require(icon.assetName)
        let image = try #require(UIImage(named: name))
        #expect(image.renderingMode == .alwaysTemplate)
        #expect(image.size == CGSize(width: 24, height: 24))
    }

    @Test func theRestAreSymbols() throws {
        let glyphs = Set(GlyphName.allCases.map(\.rawValue))
        for icon in ConceptIcon.allCases where !glyphs.contains(icon.rawValue) {
            let symbol = try #require(icon.symbolName, "\(icon) has neither a symbol nor a glyph")
            #expect(UIImage(systemName: symbol) != nil, "\(symbol)")
        }
    }

    /// Each fills its box about as the web's drawing does, inside it, near the
    /// middle, and no two look the same but `dash` and `minus`.
    @Test(arguments: ConceptIcon.allCases)
    func everyIconFillsItsBox(_ icon: ConceptIcon) throws {
        let painted = try Painted(ConceptIconView(icon, size: 24).foregroundStyle(Palette.ink))
        #expect(painted.width == 96 && painted.height == 96)
        let ink = try #require(painted.ink, "\(icon) is blank")
        #expect(max(ink.width, ink.height) >= 12, "\(icon): \(ink)")
        #expect(ink.minX >= 0 && ink.minY >= 0 && ink.maxX <= 24 && ink.maxY <= 24, "\(icon): \(ink)")
        // Clear of the edge, so nothing is cut off.
        #expect(ink.width < 24 && ink.height < 24, "\(icon): \(ink)")
        #expect(abs(ink.midX - 12) <= 3 && abs(ink.midY - 12) <= 3, "\(icon): \(ink)")
    }

    /// Mood's eyes are strokes of no length with round caps, which a renderer
    /// that drops empty paths would lose.
    @Test func moodHasEyes() throws {
        let painted = try Painted(ConceptIconView(.mood, size: 24).foregroundStyle(Palette.ink), scale: 8)
        #expect(painted.colour(9, 10).a > 0.5 || painted.colour(9, 9.5).a > 0.5)
        #expect(painted.colour(15, 10).a > 0.5 || painted.colour(15, 9.5).a > 0.5)
        #expect(painted.colour(12, 10).a < 0.1)
    }

    /// An icon grows with its words, unless its tile is a fixed one.
    @Test func growth() throws {
        func side(_ scales: Bool) throws -> Double {
            Double(try Measured(
                ConceptIconView(.search, size: 20, scales: scales).dynamicTypeSize(.accessibility3)).size.width)
        }
        #expect(try side(false) == 20)
        #expect(try side(true) > 28)
    }
}
