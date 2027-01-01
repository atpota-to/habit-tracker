// The design system's lengths and times (docs/ios/port/10-design-system.md
// §5, §13): `src/ui/tokens.css`' radius, space, size and motion groups, and
// the literal sizes §5.1, §5.3 and §5.5 name. Doubles, no CGFloat: the app's
// `DesignSystem/Tokens/Metrics.swift` and `Motion.swift` hold the same
// numbers in SwiftUI's types (A4.1 reads them here). DesignMetricsTests
// compares every token with `tokens.css`. Not ported: the `--z-*` layers
// (§5.4) and the safe areas (SwiftUI's own).

import Foundation

public enum DesignMetrics {
    /// How far a box that scrolls inside a page fades in at an edge hiding
    /// more (`--fade-edge`, §6.5).
    public static let fadeEdge = 24.0
    /// The fade rising from a bar the page runs on under (`--fade-foot`).
    public static let fadeFoot = 32.0
    /// The scroll arrow's tab on a bar's top edge (`--hint-w`, `--hint-h`;
    /// the web's since 2027-01-01, not drawn in the app yet: 00 §8, I-150).
    public static let hintW = 56.0
    public static let hintH = 26.0

    /// A done mark pops to this scale and back (`TrackerRow.module.css`).
    public static let donePopScale = 1.08
    /// Where in `Duration.step` the pop peaks, as a share of it.
    public static let donePopPeak = 0.4
    /// How far a check-in's undo strip rises as its words change.
    public static let stripRise = 4.0
    /// How far a toast sinks as it goes.
    public static let toastSink = 8.0

    // MARK: Radius (§5.1)

    public enum Radius {
        public static let checkinCard = 36.0
        public static let sheet = 32.0
        public static let hero = 32.0
        public static let heroDesk = 30.0
        public static let card = 24.0
        public static let cardLarge = 26.0
        public static let choice = 22.0
        public static let button = 20.0
        public static let field = 16.0
        public static let pick = 18.0
        public static let segment = 12.0
        public static let nav = 14.0
        public static let chip = 14.0
        public static let cell = 10.0
        public static let kbd = 6.0
        /// `--r-full` (999px on the web): draw a `Capsule` or a `Circle`.
        public static let full = Double.infinity

        // The literal radii in the web's modules.
        public static let trackerRowIcon = 11.0
        public static let trackerRowAction = 22.0
        public static let miniBar = 6.0
        public static let miniBarStub = 2.0
        public static let dayBox = 5.0
        public static let dayBoxSmall = 4.0
        public static let monthDay = 9.0
        public static let monthDaySmall = 8.0
        public static let progressSegment = 3.0
        public static let progressBar = 5.0
        public static let progressBarSmall = 4.0
        public static let standingsBar = 3.0
        public static let hBarStacked = 6.0
        public static let hBarRow = 5.0
        public static let choiceSwatch = 7.0
        public static let skeleton = 7.0
        public static let sidebarMark = 7.6
        public static let heroChip = 16.0
        public static let heroChipPad = 18.0
        public static let undoStripPad = 22.0
        public static let undoStripButtonPad = 17.0
        public static let cardPill = 14.0
        public static let cardPillPad = 15.0
    }

    // MARK: Space (§5.2)

    public enum Space {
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
        /// The phone side gutter.
        public static let gutter = 16.0
        /// Headings sit at 22 on a phone: 6 inside the gutter.
        public static let gutterTitle = 22.0
        /// The iPad main column's maximum width.
        public static let contentMax = 1120.0
        /// A sub-page's own column of rows (`--sub-max`: Settings, Check-ins,
        /// Notifications), at the main column's leading edge.
        public static let subMax = 680.0

        /// `--main-pad`, `clamp(16px, 4vw, 48px)`: of the iPad detail
        /// column's width.
        public static func mainPad(width: Double) -> Double {
            min(48, max(16, width * 0.04))
        }
    }

    // MARK: Sizes (§5.3)

    public enum Size {
        /// The minimum hit target, everywhere.
        public static let target = 44.0
        public static let buttonH = 56.0
        public static let buttonHPanel = 52.0
        public static let buttonHSmall = 44.0
        public static let fieldH = 52.0
        public static let rowHMin = 50.0
        public static let rowH = 64.0
        public static let chipH = 32.0
        public static let cell = 32.0
        public static let swatch = 44.0
        public static let checkbox = 22.0
        public static let avatar = 40.0
        public static let icon = 20.0
        /// The tab bar's row of tabs: `--tabbar-h` less what is under them.
        public static let tabbarRow = 60.0
        /// `--tabbar-inset`, `max(8px, var(--safe-bottom))`: under the tabs,
        /// the home indicator's inset where there is one, else the 8 the bar
        /// has above them.
        public static func tabbarInset(safeBottom: Double) -> Double { Swift.max(8, safeBottom) }
        /// `--tabbar-h`, `calc(60px + var(--tabbar-inset))`: it was 84, the
        /// home indicator's 24 counted whether there was one or not. The
        /// native `TabView` decides its own; place a toast by the safe area
        /// instead.
        public static func tabbarH(safeBottom: Double) -> Double { tabbarRow + tabbarInset(safeBottom: safeBottom) }
        public static let sidebarW = 232.0
        /// The sidebar column's range (00 §5).
        public static let sidebarWMin = 220.0
        public static let sidebarWMax = 260.0
        public static let railW = 320.0
        public static let railWMin = 300.0
        public static let railWMax = 340.0
        public static let inspectorW = 340.0
        /// The iPad check-in's side columns.
        public static let focusColW = 240.0
        public static let dialogMax = 520.0

        // The literal sizes §5.3 names.
        public static let startButton = 60.0
        public static let cardFootButton = 44.0
        public static let cardNudge = 56.0
        public static let pageNudge = 52.0
        public static let stepperNudge = 48.0
        public static let ratingAnswer = 132.0
        public static let ratingAnswerPage = 96.0
        public static let yesNoAnswer = 132.0
        public static let yesNoAnswerPage = 104.0
        public static let trackerRowH = 58.0
        public static let trackerRowActionW = 64.0
        public static let trackerRowActionWideW = 76.0
        public static let trackerRowActionH = 44.0
        public static let disclosureRowH = 52.0
        public static let choiceRowH = 62.0
        public static let choiceTileH = 92.0
        public static let checkboxRowH = 54.0
        public static let stepRowH = 60.0
        public static let stepDisc = 30.0
        public static let undoStripH = 48.0
        public static let undoStripHPad = 44.0
        public static let progressSegmentH = 5.0
        public static let progressSegmentHPad = 6.0
        public static let ring = 84.0
        public static let ringPhoneTile = 80.0
        /// The ring's drawing: an 80 box, radius 33, stroke 8.
        public static let ringBox = 80.0
        public static let ringRadius = 33.0
        public static let ringStroke = 8.0
        public static let queueDot = 10.0
        public static let ledgerDot = 10.0
        public static let streakDot = 8.0
        public static let iconButton = 48.0
        public static let grabberW = 40.0
        public static let grabberH = 5.0
        /// `ProgressBar`'s mark: 2 wide, reaching 4 past the bar's top and
        /// bottom, with a 1.5 ring.
        public static let progressMarkW = 2.0
        public static let progressMarkReach = 4.0
        public static let progressMarkRing = 1.5
        /// `StarRating`: five boxes, a star and the padding round it.
        public static let starBox = 44.0
        public static let star = 32.0
        public static let starPad = 6.0
        public static let starBoxSmall = 16.0
        public static let starSmall = 14.0
        public static let starPadSmall = 1.0
    }

    // MARK: Motion (§5.5)

    /// Seconds.
    public enum Duration {
        /// The next check-in card slides in from the right.
        public static let card = 0.22
        /// A toast rises, a strip makes room.
        public static let sheet = 0.24
        /// A sheet or a flow rises (a custom overlay only: the system times its own).
        public static let rise = 0.42
        /// A sheet or a flow goes back down.
        public static let sink = 0.28
        /// The next page slides in (the native push; no constant is applied).
        public static let push = 0.38
        /// A flow's next step; a done mark's pop; a bar's moving fill.
        public static let step = 0.30
        /// Another place: a crossfade.
        public static let tab = 0.16
        /// The splash dissolves into the app.
        public static let reveal = 0.48
        /// The reduced-motion replacement for the slides.
        public static let fade = 0.12
        /// Press and hover feedback.
        public static let quick = 0.12
    }

    /// A timing curve's two control points, as `cubic-bezier` takes them.
    public struct Curve: Sendable, Hashable {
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
        public static let easeOut = Curve(0.2, 0.8, 0.2, 1)
        /// `--ease-in-out`.
        public static let easeInOut = Curve(0.4, 0, 0.2, 1)
        /// `--ease-settle`: fast, then a long soft stop.
        public static let settle = Curve(0.32, 0.72, 0, 1)
    }
}
