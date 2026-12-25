// The colours views read are TrackerKit's tokens in both appearances
// (docs/ios/port/10-design-system.md §3).

import SwiftUI
import Testing
import TrackerKit
import UIKit

@testable import Tracker

@Suite struct ColourTokenTests {
    private func expect(_ colour: Color, is token: ThemedColor, within tolerance: Double = 0.01, _ name: String) {
        let ui = UIColor(colour)
        #expect(isNear(channels(ui, .light), token.light, within: tolerance), "\(name) in light")
        #expect(isNear(channels(ui, .dark), token.dark, within: tolerance), "\(name) in dark")
    }

    @Test func everyPaletteColourIsItsToken() {
        for entry in PaletteGroup.all.flatMap(\.entries) { expect(entry.colour, is: entry.token, entry.name) }
    }

    /// Every token of the web has its `Palette` colour, by the same name in
    /// Swift's spelling, and the four shadow colours besides.
    @Test func paletteHasEveryToken() {
        func swift(_ css: String) -> String {
            let words = css.drop { $0 == "-" }.split(separator: "-")
            return words.enumerated().reduce(into: "") { name, word in
                let numbered = word.element.first?.isNumber == true
                name += word.offset == 0 || numbered ? String(word.element) : word.element.capitalized
            }
        }
        let shadows: Set = ["raisedShadow", "sheetShadow", "dialogShadow", "cardShadow"]
        let names = PaletteGroup.all.flatMap(\.entries).map(\.name)
        #expect(Set(names).count == names.count)
        #expect(Set(names).subtracting(shadows) == Set(NeutralTokens.byCSSName.keys.map(swift)))
        #expect(shadows.isSubset(of: names))
        // And each shows the token of its own name, not a neighbour's.
        let tokens = Dictionary(uniqueKeysWithValues: PaletteGroup.all.flatMap(\.entries).map { ($0.name, $0.token) })
        for (css, token) in NeutralTokens.byCSSName { #expect(tokens[swift(css)] == token, "\(css)") }
    }

    @Test(arguments: TrackerLabel.allCases)
    func everyRoleIsItsToken(_ label: TrackerLabel) {
        for role in LabelRole.allCases {
            expect(label.palette[role], is: LabelTokens.color(role, label), "\(label) \(role)")
        }
    }

    @Test(arguments: TrackerLabel.allCases)
    func everyMixIsItsComposite(_ label: TrackerLabel) {
        for kind in LabelComposite.allCases {
            let want = ThemedColor(
                light: Contrast.composite(kind, label: label, theme: .light),
                dark: Contrast.composite(kind, label: label, theme: .dark))
            expect(label.mix(kind), is: want, "\(label) \(kind)")
        }
    }

    /// SwiftUI resolves a dynamic colour off the main thread as well as on it:
    /// a provider that took the module's MainActor default would trap here.
    @Test func coloursResolveOffTheMainActor() async {
        let colour = Palette.ink
        let resolved = await Task.detached { channels(UIColor(colour), .dark) }.value
        #expect(isNear(resolved, NeutralTokens.ink.dark))
    }

    /// While Increase Contrast is on, small words are 7:1 on every surface and
    /// the outlines 3:1.
    @Test func increaseContrastMakesWordsAndLinesStronger() {
        func ratio(_ colour: Color, on ground: ThemedColor, _ theme: ThemedColor.Theme) -> Double {
            let traits = UITraitCollection { traits in
                traits.userInterfaceStyle = theme == .dark ? .dark : .light
                traits.accessibilityContrast = .high
            }
            var (r, g, b, a) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
            UIColor(colour).resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: &a)
            return Contrast.ratio(RGBA(r: r * 255, g: g * 255, b: b * 255, a: a), ground[theme])
        }
        let grounds = [NeutralTokens.page, NeutralTokens.canvas, NeutralTokens.surface, NeutralTokens.sunken]
        for theme in [ThemedColor.Theme.light, .dark] {
            for ground in grounds {
                for words in [Palette.dim, Palette.faint] { #expect(ratio(words, on: ground, theme) >= 7) }
                for line in [Palette.line, Palette.lineField, Palette.lineStrong, Palette.lineDash, Palette.iconDim] {
                    #expect(ratio(line, on: ground, theme) >= 3)
                }
            }
            for words in [Palette.checkinDim, Palette.checkinFaint] {
                #expect(ratio(words, on: NeutralTokens.checkinPage, theme) >= 7)
            }
            // A step to do is seen on the page, and told from the ones done.
            for ground in [NeutralTokens.page, NeutralTokens.canvas, NeutralTokens.ink] {
                #expect(ratio(Palette.stepTodo, on: ground, theme) >= 3)
            }
        }
    }

    /// `color-mix(in srgb, …)` is a mix of the sRGB numbers themselves.
    @Test func cssMixMixesInSRGB() {
        let mix = Color.cssMix(Palette.white, 0.25, TrackerLabel.brick.palette.solid)
        for (style, theme) in [(UIUserInterfaceStyle.light, ThemedColor.Theme.light), (.dark, .dark)] {
            let (a, b) = (NeutralTokens.white[theme], LabelTokens.color(.solid, .brick)[theme])
            let want = RGBA(
                r: a.r * 0.25 + b.r * 0.75, g: a.g * 0.25 + b.g * 0.75, b: a.b * 0.25 + b.b * 0.75, a: 1)
            #expect(isNear(channels(UIColor(mix), style), want, within: 0.6), "\(theme)")
        }
    }

    /// §3.4's mixes, made where they are used, come to the values the contrast
    /// check measures.
    @Test(arguments: TrackerLabel.allCases)
    func cssMixAgreesWithTheComposites(_ label: TrackerLabel) {
        let l = label.palette
        for (mix, kind) in [
            (Color.cssMix(l.tint, 0.85, l.mark), LabelComposite.tint85Mark),
            (Color.cssMix(l.tint, 0.92, l.mark), .tint92Mark),
            (Color.cssMix(l.tint, 0.90, l.ink), .tint90Ink),
        ] {
            for (style, theme) in [(UIUserInterfaceStyle.light, ThemedColor.Theme.light), (.dark, .dark)] {
                let want = Contrast.composite(kind, label: label, theme: theme)
                #expect(isNear(channels(UIColor(mix), style), want, within: 0.6), "\(label) \(kind) \(theme)")
            }
        }
    }

    /// The launch screen, the first page behind it and TrackerKit's page are
    /// one colour, so opening the app never flashes (§3.6).
    @Test func theLaunchColourIsThePage() throws {
        let launch = try #require(UIColor(named: "LaunchBackground"))
        for style in [UIUserInterfaceStyle.light, .dark] {
            #expect(isNear(channels(launch, style), channels(UIColor(Palette.page), style)))
        }
    }
}

/// What a view inherits (§3.1, §9.8).
@Suite @MainActor struct DesignEnvironmentTests {
    private struct Reader: View {
        let read: (TrackerLabel, SurfaceTone) -> Void
        @Environment(\.trackerLabel) private var label
        @Environment(\.surfaceTone) private var tone

        var body: some View {
            read(label, tone)
            return Color.clear
        }
    }

    private func seen(_ wrap: (Reader) -> some View) -> (TrackerLabel, SurfaceTone)? {
        var seen: (TrackerLabel, SurfaceTone)?
        _ = ImageRenderer(content: wrap(Reader { seen = ($0, $1) }).frame(width: 10, height: 10)).cgImage
        return seen
    }

    @Test func aLabelIsInheritedAndNilKeepsIt() throws {
        #expect(try #require(seen { $0 }) == (.grey, .page))
        #expect(try #require(seen { $0.trackerLabel(.plum) }).0 == .plum)
        #expect(try #require(seen { $0.trackerLabel(nil).trackerLabel(.plum) }).0 == .plum)
        #expect(try #require(seen { $0.trackerLabel(.moss).trackerLabel(.plum) }).0 == .moss)
        #expect(try #require(seen { $0.surfaceTone(.solid) }).1 == .solid)
    }

    @Test func focusTakesTheSurfacesColour() {
        for label in TrackerLabel.allCases {
            #expect(SurfaceTone.page.focusTint(label) == Palette.ink)
            #expect(SurfaceTone.checkin.focusTint(label) == Palette.checkinFocus)
            #expect(SurfaceTone.solid.focusTint(label) == label.palette.onSolid)
        }
    }
}
