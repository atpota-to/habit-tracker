// The type scale as it is drawn (docs/ios/port/10-design-system.md §4): the
// font each role asks for is bundled, its words sit in the middle of a line of
// the web's height, and it grows, and stops growing, as the spec says.

import SwiftUI
import Testing
import TrackerKit
import UIKit

@testable import Tracker

@MainActor @Suite struct TypographyTests {
    /// SwiftUI rounds what it lays out to whole pixels.
    private let pixel = 1 / Double(UITraitCollection.current.displayScale)

    @Test func everyFontIsBundled() {
        for face in [ConceptFace.display, .text] {
            for weight in ConceptWeight.allCases {
                let name = conceptFontName(face, weight)
                #expect(UIFont(name: name, size: 16)?.fontName == name, "\(name)")
            }
        }
        for role in TypeRole.allCases where role.spec.face == .display {
            #expect(role.spec.weight >= .bold, "\(role): Gabarito has no weight under 700")
        }
    }

    /// The ascent and descent the centring is worked out from are the files'.
    @Test func faceMetricsAreTheFonts() throws {
        for face in [ConceptFace.display, .text] {
            for weight in ConceptWeight.allCases {
                let font = try #require(UIFont(name: conceptFontName(face, weight), size: 1000))
                #expect(abs(font.ascender / 1000 - face.ascent) < 0.0001, "\(font.fontName)")
                #expect(abs(-font.descender / 1000 - face.descent) < 0.0001, "\(font.fontName)")
                #expect(font.leading == 0, "\(font.fontName)")
            }
        }
    }

    /// A line is the web's height, the next one the same further on, and the
    /// baseline is where CSS puts it: ascent and descent centred in the line.
    @Test(arguments: TypeRole.allCases)
    func wordsAreCentredInTheirLine(_ role: TypeRole) throws {
        let spec = role.spec
        let baseline = (spec.line + spec.size * Double(spec.face.ascent - spec.face.descent)) / 2
        let one = try Measured(Text(verbatim: "Hx").type(role))
        #expect(abs(one.size.height - spec.line) <= pixel, "\(role): \(one.size.height)")
        #expect(abs(one.firstBaseline - baseline) <= pixel, "\(role): \(one.firstBaseline), not \(baseline)")
        #expect(one.firstBaseline == one.lastBaseline)

        // Where the letters are painted, not only where layout says they are.
        let painted = try Painted(Text(verbatim: "H").type(role))
        let ink = try #require(painted.ink)
        #expect(abs(ink.maxY - baseline) <= 0.75, "\(role): painted to \(ink.maxY), baseline \(baseline)")
        #expect(abs(ink.midY - spec.line / 2) <= 1, "\(role): capitals centred on \(ink.midY) of \(spec.line)")

        guard !spec.isFigure else { return }
        let three = try Measured(Text(verbatim: "Hx\nHx\nHx").type(role))
        #expect(abs(three.size.height - spec.line * 3) <= pixel, "\(role): \(three.size.height)")
        #expect(abs(three.lastBaseline - three.firstBaseline - spec.line * 2) <= pixel)
    }

    /// A figure too wide for its slot shrinks on one line, whose height it
    /// keeps, and stays in the middle of it.
    @Test(arguments: [0.95, 0.8, 0.6])
    func aFigureShrinksInItsLine(_ share: Double) throws {
        let words = Text(verbatim: "1:06:12").type(.clockCard)
        let whole = try Measured(words)
        let narrow = try Measured(words, in: CGSize(width: whole.size.width * share, height: 400))
        #expect(Double(narrow.size.width) <= Double(whole.size.width) * share + pixel)
        #expect(abs(Double(narrow.size.height) - 90) <= pixel)
        let slot = CGSize(width: whole.size.width * share, height: 90)
        let ink = try #require(try Painted.inWindow(words, size: slot).ink)
        #expect(abs(Double(ink.midY) - 45) <= 1, "\(ink)")
        #expect(ink.minX >= 0 && ink.maxX <= slot.width + pixel, "\(ink)")
    }

    /// A figure stepped down to fit its slot keeps its line's height, so
    /// nothing round it moves, and stays in the middle of it.
    @Test func aFittedFigureKeepsItsLine() throws {
        let fitted = Text(verbatim: "157.4").type(.amountCard, fitted: 60)
        #expect(abs(try Measured(fitted).size.height - 100) <= pixel)
        let ink = try #require(try Painted(fitted).ink)
        #expect(abs(ink.midY - 50) <= 1, "\(ink)")
        #expect(ink.height < 48)
    }

    private func height(_ role: TypeRole, at size: DynamicTypeSize) throws -> Double {
        Double(try Measured(Text(verbatim: "Hx").type(role).dynamicTypeSize(size)).size.height)
    }

    /// Words grow with their style to the largest accessibility size; figures
    /// stop at the largest ordinary one; initials never grow.
    @Test(arguments: TypeRole.allCases)
    func growth(_ role: TypeRole) throws {
        let spec = role.spec
        let (small, plain, large, largest) = try (
            height(role, at: .xSmall), height(role, at: .large), height(role, at: .xxxLarge),
            height(role, at: .accessibility5))
        #expect(abs(plain - spec.line) <= pixel)
        guard spec.style != nil else {
            #expect(small == plain && large == plain && largest == plain)
            return
        }
        #expect(small <= plain && large > plain)
        #expect(spec.isFigure ? largest == large : largest > large, "\(role): \(large), \(largest)")
        #expect(Double(role.size(at: .large)) == spec.size)
        #expect(role.size(at: .accessibility5) == role.size(at: spec.isFigure ? .xxxLarge : .accessibility5))
        // The font and its line grow together, so words keep their middle.
        #expect(abs(role.size(at: .xxxLarge) / spec.size - large / spec.line) < 0.04, "\(role)")
    }

    /// Every digit is as wide as every other, in both faces.
    @Test(arguments: [TypeRole.amountCard, .heroNumber, .tileMD, .row, .caption])
    func digitsAreTabular(_ role: TypeRole) throws {
        let widths = try (0...9).map { try Measured(Text(verbatim: String(repeating: "\($0)", count: 8)).type(role)).size.width }
        #expect((widths.max() ?? 0) - (widths.min() ?? 0) <= pixel + 0.001, "\(widths)")
    }

    /// A role of words leaves the caller's line limit alone; a figure sets one.
    @Test func lineLimits() throws {
        let words = String(repeating: "Evening check-in ", count: 12)
        let slot = CGSize(width: 160, height: 4000)
        #expect(try Measured(Text(verbatim: words).type(.row), in: slot).size.height > 100)
        #expect(abs(try Measured(Text(verbatim: words).type(.row).lineLimit(2), in: slot).size.height - 44) <= pixel)
        // Its words shrink to half before they are cut short.
        let figure = Text(verbatim: "14.1 km").type(.solidHeroValue)
        #expect(try Measured(figure).size.width > slot.width)
        #expect(abs(try Measured(figure, in: slot).size.height - 60) <= pixel)
    }

    /// Bold Text steps each role one file heavier; the heaviest stays.
    @Test func boldTextIsAWeightHeavier() throws {
        #expect(ConceptWeight.allCases.map(\.bolder) == [.medium, .semibold, .bold, .heavy, .heavy])
        func width(_ role: TypeRole, weight: ConceptWeight? = nil, bold: Bool = false) throws -> Double {
            Double(try Measured(
                Text(verbatim: "Evening check-in Evening check-in").type(role, weight: weight)
                    .environment(\.legibilityWeight, bold ? .bold : .regular)).size.width)
        }
        #expect(try width(.row, bold: true) == width(.row, weight: TypeRole.row.spec.weight.bolder))
        #expect(try width(.row, bold: true) != width(.row))
        #expect(try width(.title, bold: true) == width(.title))
    }
}
