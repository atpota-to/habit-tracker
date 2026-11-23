import Foundation
import Testing
import TrackerKit

/// 10 §5: `DesignMetrics` against `src/ui/tokens.css`. The constants are
/// written by hand from the spec's tables, so `js-design-metrics.json`
/// (`ios/Tools/trackerkit-data/design-pure.mjs`) carries every radius,
/// space, size, layer and motion token the CSS declares, and each must have
/// its constant here with the same number.
@Suite struct DesignMetricsTests {
    private struct Fixture: Decodable {
        var radius: [Token]
        var space: [Token]
        var sizes: [Token]
        var layers: [Token]
        var motion: [Token]
        var reducedMotion: [Token]

        /// One declaration: a length in px, a duration in ms, a plain
        /// number, a cubic-bezier's four numbers, clamp(px, vw, px), an
        /// env() inset, or var() of another token.
        struct Token: Decodable {
            var token: String
            var px: Double?
            var ms: Double?
            var number: Double?
            var bezier: [Double]?
            var clamp: [Double]?
            var env: String?
            var `var`: String?
        }
    }

    private static func load() throws -> Fixture {
        try JSCoreFixture.load("js-design-metrics")
    }

    /// Holds a group of the CSS to its constants: the same tokens, in the
    /// CSS's order, each with the same number.
    private static func hold(_ tokens: [Fixture.Token], to constants: [(String, Double)], _ group: String) {
        #expect(tokens.map(\.token) == constants.map(\.0), "\(group): tokens.css and DesignMetrics do not list the same tokens")
        for (token, constant) in zip(tokens, constants) where token.token == constant.0 {
            // A length is px, a duration ms, a layer a plain number.
            let css = token.px ?? token.ms.map { $0 / 1000 } ?? token.number
            #expect(css == constant.1, "\(token.token) is \(css.map { "\($0)" } ?? "not a number") in tokens.css")
        }
    }

    @Test func radiiAreTheCSSs() throws {
        typealias R = DesignMetrics.Radii
        var tokens = try Self.load().radius
        // A pill: the CSS says 999px, Swift draws a Capsule (10 §5.1).
        let last = tokens.popLast()
        let full = try #require(last)
        #expect(full.token == "--r-full" && full.px == 999)
        #expect(R.full == .infinity)
        Self.hold(tokens, to: [
            ("--r-checkin-card", R.checkinCard), ("--r-sheet", R.sheet), ("--r-hero", R.hero), ("--r-hero-desk", R.heroDesk),
            ("--r-card", R.card), ("--r-card-lg", R.cardLarge), ("--r-choice", R.choice), ("--r-button", R.button),
            ("--r-field", R.field), ("--r-pick", R.pick), ("--r-segment", R.segment), ("--r-nav", R.nav), ("--r-chip", R.chip),
            ("--r-cell", R.cell), ("--r-kbd", R.kbd),
        ], "Radius")
    }

    @Test func spaceIsTheCSSs() throws {
        typealias S = DesignMetrics.Spacing
        var tokens = try Self.load().space
        // --main-pad is a clamp(), held to its three numbers below.
        let padAt = try #require(tokens.firstIndex { $0.token == "--main-pad" })
        let pad = tokens.remove(at: padAt)
        #expect(pad.clamp == [S.mainPadMin, S.mainPadShare * 100, S.mainPadMax])
        Self.hold(tokens, to: [
            ("--s-1", S.s1), ("--s-2", S.s2), ("--s-3", S.s3), ("--s-4", S.s4), ("--s-5", S.s5), ("--s-6", S.s6), ("--s-7", S.s7),
            ("--s-8", S.s8), ("--s-10", S.s10), ("--s-12", S.s12), ("--s-14", S.s14), ("--s-16", S.s16), ("--gutter", S.gutter),
            ("--gutter-title", S.gutterTitle), ("--content-max", S.contentMax),
        ], "Space")
    }

    @Test func mainPadIsFourPercentBetweenSixteenAndFortyEight() {
        typealias S = DesignMetrics.Spacing
        #expect(S.mainPad(width: 320) == 16)
        #expect(S.mainPad(width: 400) == 16)
        #expect(S.mainPad(width: 800) == 32)
        #expect(S.mainPad(width: 1000) == 40)
        #expect(S.mainPad(width: 1200) == 48)
        #expect(S.mainPad(width: 1366) == 48)
    }

    @Test func sizesAreTheCSSs() throws {
        typealias Z = DesignMetrics.Sizes
        var tokens = try Self.load().sizes
        // The safe-area insets are the system's on iOS: no constant (10 §5.3).
        let insets = tokens.filter { $0.env != nil }
        #expect(insets.map(\.token) == ["--safe-top", "--safe-bottom"])
        tokens.removeAll { $0.env != nil }
        Self.hold(tokens, to: [
            ("--target", Z.target), ("--button-h", Z.buttonHeight), ("--button-h-panel", Z.buttonHeightPanel),
            ("--button-h-sm", Z.buttonHeightSmall), ("--field-h", Z.fieldHeight), ("--row-h-min", Z.rowHeightMin), ("--row-h", Z.rowHeight),
            ("--chip-h", Z.chipHeight), ("--cell", Z.cell), ("--swatch", Z.swatch), ("--checkbox", Z.checkbox), ("--avatar-size", Z.avatar),
            ("--icon", Z.icon), ("--tabbar-h", Z.tabBarHeight), ("--sidebar-w", Z.sidebarWidth), ("--rail-w", Z.railWidth),
            ("--inspector-w", Z.inspectorWidth), ("--focus-col-w", Z.focusColumnWidth), ("--dialog-max", Z.dialogMax),
        ], "Sizes")
    }

    @Test func layersAreTheCSSs() throws {
        typealias L = DesignMetrics.Layers
        Self.hold(try Self.load().layers, to: [("--z-bar", L.bar), ("--z-overlay", L.overlay), ("--z-toast", L.toast)], "Layers")
    }

    @Test func motionIsTheCSSs() throws {
        typealias D = DesignMetrics.Durations
        typealias C = DesignMetrics.MotionCurve
        let tokens = try Self.load().motion
        // Durations are ms in the CSS and seconds here.
        Self.hold(tokens.filter { $0.ms != nil }, to: [
            ("--dur-card", D.card), ("--dur-sheet", D.sheet), ("--dur-rise", D.rise), ("--dur-sink", D.sink), ("--dur-push", D.push),
            ("--dur-step", D.step), ("--dur-tab", D.tab), ("--dur-fade", D.fade), ("--dur-quick", D.quick),
        ], "Motion durations")

        let curves = tokens.filter { $0.bezier != nil }
        let constants: [(String, C)] = [("--ease-out", .easeOut), ("--ease-in-out", .easeInOut), ("--ease-settle", .settle)]
        #expect(curves.map(\.token) == constants.map(\.0))
        for (token, constant) in zip(curves, constants) {
            #expect(token.bezier == [constant.1.x1, constant.1.y1, constant.1.x2, constant.1.y2], "\(token.token)")
        }

        // What is left is --motion-slide: 1, and 0 under reduced motion.
        let rest = tokens.filter { $0.ms == nil && $0.bezier == nil }
        #expect(rest.map(\.token) == ["--motion-slide"])
        #expect(rest.first?.number == DesignMetrics.slideFactor(reduceMotion: false))
    }

    /// 10 §5.5's numbers as the section prints them.
    @Test func durationsInSeconds() {
        typealias D = DesignMetrics.Durations
        #expect([D.card, D.sheet, D.rise, D.sink, D.push, D.step, D.tab, D.fade, D.quick] == [0.22, 0.24, 0.42, 0.28, 0.38, 0.30, 0.16, 0.12, 0.12])
        #expect(DesignMetrics.MotionCurve.easeOut == DesignMetrics.MotionCurve(0.2, 0.8, 0.2, 1))
        #expect(DesignMetrics.MotionCurve.easeInOut == DesignMetrics.MotionCurve(0.4, 0, 0.2, 1))
        #expect(DesignMetrics.MotionCurve.settle == DesignMetrics.MotionCurve(0.32, 0.72, 0, 1))
    }

    @Test func slidesBecomeAFadeUnderReducedMotion() throws {
        typealias D = DesignMetrics.Durations
        let reduced = try Self.load().reducedMotion
        // The block turns these five into --dur-fade and the slide into 0.
        let faded = reduced.filter { $0.var != nil }
        #expect(faded.allSatisfy { $0.var == "--dur-fade" })
        #expect(faded.map(\.token) == ["--dur-card", "--dur-sheet", "--dur-rise", "--dur-sink", "--dur-step"])
        #expect(D.fadesWhenReduced == [D.card, D.sheet, D.rise, D.sink, D.step])
        let slide = reduced.filter { $0.var == nil }
        #expect(slide.map(\.token) == ["--motion-slide"])
        #expect(slide.first?.number == DesignMetrics.slideFactor(reduceMotion: true))

        for duration in D.fadesWhenReduced { #expect(D.reduced(duration) == D.fade) }
        #expect(D.reduced(D.push) == D.push)
        #expect(D.reduced(D.tab) == D.tab)
        #expect(D.reduced(D.quick) == D.quick)
    }
}
