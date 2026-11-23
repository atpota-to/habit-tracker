// The lengths, layers and timings of src/ui/tokens.css (10 §5), as plain
// `Double`s: points for a length, seconds for a duration. The app's
// `Radius`, `Space`, `Size` and `Motion` (DesignSystem/Tokens/Metrics.swift)
// are these numbers as `CGFloat` and `Animation`; the chart maths and the
// tests read them here, where there is no SwiftUI.
//
// Written by hand from 10 §5's tables, which give each token its Swift name.
// `DesignMetricsTests` holds every value to `tokens.css` through
// Fixtures/js-design-metrics.json, and fails when the CSS gains a token this
// file has no constant for.

/// The design system's numbers (10 §5). A group is named for what it holds,
/// not `Radius`, `Space` or `Size`: those are the app's own types (00 C-25).
public enum DesignMetrics {
    /// Corner radii (`--r-*`, 10 §5.1), in points.
    public enum Radii {
        /// `--r-checkin-card`: the check-in card and its peek.
        public static let checkinCard = 36.0
        /// `--r-sheet`: a sheet's top, SolidPanel's top.
        public static let sheet = 32.0
        /// `--r-hero`: the phone's CheckinHero.
        public static let hero = 32.0
        /// `--r-hero-desk`: the iPad hero, SolidHero's band on iPad.
        public static let heroDesk = 30.0
        /// `--r-card`: cards, tiles on iPad, FeedCard on a phone, LevelCard.
        public static let card = 24.0
        /// `--r-card-lg`: Card, tiles on a phone, FeedCard on iPad, dialogs.
        public static let cardLarge = 26.0
        /// `--r-choice`: ChoiceCard, CheckinCatchUp, AmountInput's field.
        public static let choice = 22.0
        /// `--r-button`: primary buttons, Start, rating answers on a phone.
        public static let button = 20.0
        /// `--r-field`: fields, the iPad segmented track, toast, menu.
        public static let field = 16.0
        /// `--r-pick`: quick picks on a card, a medium button.
        public static let pick = 18.0
        /// `--r-segment`: segments on iPad, medium chips, a 40pt RowIcon.
        public static let segment = 12.0
        /// `--r-nav`: nav items, small buttons, the check-in card's foot.
        public static let nav = 14.0
        /// `--r-chip`: chips, segments on a phone.
        public static let chip = 14.0
        /// `--r-cell`: ledger cells, a 32pt RowIcon, menu items.
        public static let cell = 10.0
        /// `--r-kbd`: a key hint.
        public static let kbd = 6.0
        /// `--r-full`: pills, avatars, icon buttons. The CSS writes 999px for
        /// "as round as it goes"; draw a `Capsule` or a `Circle`.
        public static let full = Double.infinity
    }

    /// The 4pt space scale and the page's gutters (10 §5.2), in points.
    public enum Spacing {
        public static let s1 = 4.0
        public static let s2 = 8.0
        public static let s3 = 12.0
        public static let s4 = 16.0
        public static let s5 = 20.0
        public static let s6 = 24.0
        public static let s7 = 28.0
        public static let s8 = 32.0
        public static let s10 = 40.0
        public static let s12 = 48.0
        public static let s14 = 56.0
        public static let s16 = 64.0
        /// `--gutter`: the phone's side gutter.
        public static let gutter = 16.0
        /// `--gutter-title`: where headings sit on a phone, 6 inside the gutter.
        public static let gutterTitle = 22.0
        /// `--content-max`: the widest the iPad's main column grows.
        public static let contentMax = 1120.0

        /// The three numbers of `--main-pad: clamp(16px, 4vw, 48px)`.
        public static let mainPadMin = 16.0
        public static let mainPadMax = 48.0
        /// 4vw: this share of the width.
        public static let mainPadShare = 0.04

        /// `--main-pad` for a column `width` points wide: 4% of it, held
        /// between 16 and 48. On iPad the width is the detail column's.
        public static func mainPad(width: Double) -> Double {
            min(mainPadMax, max(mainPadMin, width * mainPadShare))
        }
    }

    /// Control and layout sizes (10 §5.3), in points.
    public enum Sizes {
        /// `--target`: the least hit target, everywhere.
        public static let target = 44.0
        /// `--button-h`: a primary button.
        public static let buttonHeight = 56.0
        /// `--button-h-panel`: a primary button in an iPad panel.
        public static let buttonHeightPanel = 52.0
        /// `--button-h-sm`: header and row buttons.
        public static let buttonHeightSmall = 44.0
        /// `--field-h`: a text field, a medium Pick, a toast's least height.
        public static let fieldHeight = 52.0
        /// `--row-h-min`: a list row with no subtitle.
        public static let rowHeightMin = 50.0
        /// `--row-h`: a list row with a subtitle.
        public static let rowHeight = 64.0
        /// `--chip-h`: a chip, the hero's queue chip.
        public static let chipHeight = 32.0
        /// `--cell`: a ledger cell.
        public static let cell = 32.0
        /// `--swatch`: a colour swatch.
        public static let swatch = 44.0
        /// `--checkbox`.
        public static let checkbox = 22.0
        /// `--avatar-size`: the default avatar.
        public static let avatar = 40.0
        /// `--icon`: the default icon.
        public static let icon = 20.0
        /// `--tabbar-h`: the web's tab bar with the home indicator. A native
        /// `TabView` decides its own height; read the safe area instead.
        public static let tabBarHeight = 84.0
        /// `--sidebar-w`: the iPad sidebar column.
        public static let sidebarWidth = 232.0
        /// `--rail-w`: the iPad rail (it may run from 300 to 340).
        public static let railWidth = 320.0
        /// `--inspector-w`: the iPad inspector.
        public static let inspectorWidth = 340.0
        /// `--focus-col-w`: the iPad check-in's side columns.
        public static let focusColumnWidth = 240.0
        /// `--dialog-max`: an iPad dialog's width.
        public static let dialogMax = 520.0
    }

    /// The web's stacking order (`--z-*`, 10 §5.4). SwiftUI needs none of
    /// them beyond a `zIndex` inside one `ZStack`; they are here so the
    /// token file is whole.
    public enum Layers {
        public static let bar = 10.0
        public static let overlay = 100.0
        public static let toast = 200.0
    }

    /// Durations (`--dur-*`, 10 §5.5), in seconds.
    public enum Durations {
        /// `--dur-card`: the next check-in card slides in.
        public static let card = 0.22
        /// `--dur-sheet`: a toast rises, a strip makes room, a scrim fades.
        public static let sheet = 0.24
        /// `--dur-rise`: a sheet or a flow rises (the system's on iOS).
        public static let rise = 0.42
        /// `--dur-sink`: a sheet or a flow goes back down.
        public static let sink = 0.28
        /// `--dur-push`: the next page slides in over the last.
        public static let push = 0.38
        /// `--dur-step`: a flow's next step.
        public static let step = 0.30
        /// `--dur-tab`: another place, a crossfade.
        public static let tab = 0.16
        /// `--dur-fade`: what a slide becomes under reduced motion.
        public static let fade = 0.12
        /// `--dur-quick`: press and hover feedback.
        public static let quick = 0.12

        /// The durations the web turns into `fade` under reduced motion
        /// (`tokens.css`, the `prefers-reduced-motion` block): a slide
        /// becomes a fade. `push`, `tab` and `quick` keep their own.
        public static let fadesWhenReduced: [Double] = [card, sheet, rise, sink, step]

        /// One of this group's durations as it runs under Reduce Motion.
        public static func reduced(_ duration: Double) -> Double {
            fadesWhenReduced.contains(duration) ? fade : duration
        }
    }

    /// A `cubic-bezier(x1, y1, x2, y2)` timing curve: its two control points.
    public struct MotionCurve: Sendable, Hashable {
        public var x1: Double
        public var y1: Double
        public var x2: Double
        public var y2: Double

        public init(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) {
            self.x1 = x1
            self.y1 = y1
            self.x2 = x2
            self.y2 = y2
        }

        /// `--ease-out`.
        public static let easeOut = MotionCurve(0.2, 0.8, 0.2, 1)
        /// `--ease-in-out`.
        public static let easeInOut = MotionCurve(0.4, 0, 0.2, 1)
        /// `--ease-settle`: a sheet, a page or a step settling, fast and then
        /// a long soft stop.
        public static let settle = MotionCurve(0.32, 0.72, 0, 1)
    }

    /// `--motion-slide`: what a slide's distance is multiplied by, 1, or 0
    /// under Reduce Motion.
    public static func slideFactor(reduceMotion: Bool) -> Double {
        reduceMotion ? 0 : 1
    }
}
