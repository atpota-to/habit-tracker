// Concept D's lengths and motion in SwiftUI's types (docs/ios/port/
// 10-design-system.md §5). The numbers are TrackerKit's `DesignMetrics`, which
// a test holds to `src/ui/tokens.css`; this file only gives them the types
// views take.

import SwiftUI
import TrackerKit

/// Corner radii (§5.1). Draw them with `.rounded(_:)`, the system's continuous
/// corner; a pill is a `Capsule`, a dot a `Circle`.
nonisolated enum Radius {
    /// The check-in card and its peek.
    static let checkinCard: CGFloat = DesignMetrics.Radius.checkinCard
    /// A sheet's top, SolidPanel's top.
    static let sheet: CGFloat = DesignMetrics.Radius.sheet
    /// The hero on iPhone.
    static let hero: CGFloat = DesignMetrics.Radius.hero
    /// The hero on iPad, SolidHero's band there.
    static let heroDesk: CGFloat = DesignMetrics.Radius.heroDesk
    /// Tiles on iPad, FeedCard on iPhone, LevelCard, an empty card, panels.
    static let card: CGFloat = DesignMetrics.Radius.card
    /// Card, tiles on iPhone, FeedCard on iPad, dialogs.
    static let cardLarge: CGFloat = DesignMetrics.Radius.cardLarge
    /// ChoiceCard, a checkbox list, AmountInput's field.
    static let choice: CGFloat = DesignMetrics.Radius.choice
    /// Primary buttons, Start, a card row.
    static let button: CGFloat = DesignMetrics.Radius.button
    /// Fields, the segmented track on iPad, a disclosure, a toast, a menu.
    static let field: CGFloat = DesignMetrics.Radius.field
    /// Quick picks on a card, a medium button, the segmented track on iPhone.
    static let pick: CGFloat = DesignMetrics.Radius.pick
    /// Segments on iPad, a row's highlight, medium chips.
    static let segment: CGFloat = DesignMetrics.Radius.segment
    /// Sidebar items.
    static let nav: CGFloat = DesignMetrics.Radius.nav
    /// Chips, segments on iPhone, small buttons, a card's foot buttons.
    static let chip: CGFloat = DesignMetrics.Radius.chip
    /// Ledger cells, a small row icon, menu items.
    static let cell: CGFloat = DesignMetrics.Radius.cell
    /// A key hint.
    static let kbd: CGFloat = DesignMetrics.Radius.kbd

    // The literal radii in the web's modules.
    static let trackerRowIcon: CGFloat = DesignMetrics.Radius.trackerRowIcon
    static let trackerRowAction: CGFloat = DesignMetrics.Radius.trackerRowAction
    static let miniBar: CGFloat = DesignMetrics.Radius.miniBar
    static let miniBarStub: CGFloat = DesignMetrics.Radius.miniBarStub
    static let dayBox: CGFloat = DesignMetrics.Radius.dayBox
    static let dayBoxSmall: CGFloat = DesignMetrics.Radius.dayBoxSmall
    static let monthDay: CGFloat = DesignMetrics.Radius.monthDay
    static let monthDaySmall: CGFloat = DesignMetrics.Radius.monthDaySmall
    static let progressSegment: CGFloat = DesignMetrics.Radius.progressSegment
    static let progressBar: CGFloat = DesignMetrics.Radius.progressBar
    static let progressBarSmall: CGFloat = DesignMetrics.Radius.progressBarSmall
    static let standingsBar: CGFloat = DesignMetrics.Radius.standingsBar
    static let hBarStacked: CGFloat = DesignMetrics.Radius.hBarStacked
    static let hBarRow: CGFloat = DesignMetrics.Radius.hBarRow
    static let choiceSwatch: CGFloat = DesignMetrics.Radius.choiceSwatch
    static let skeleton: CGFloat = DesignMetrics.Radius.skeleton
    static let sidebarMark: CGFloat = DesignMetrics.Radius.sidebarMark
    static let heroChip: CGFloat = DesignMetrics.Radius.heroChip
    static let heroChipPad: CGFloat = DesignMetrics.Radius.heroChipPad
    static let undoStripPad: CGFloat = DesignMetrics.Radius.undoStripPad
    static let undoStripButtonPad: CGFloat = DesignMetrics.Radius.undoStripButtonPad
    static let cardPill: CGFloat = DesignMetrics.Radius.cardPill
    static let cardPillPad: CGFloat = DesignMetrics.Radius.cardPillPad
}

/// The 4-point spacing scale and the page's gutters (§5.2).
nonisolated enum Space {
    static let s1: CGFloat = DesignMetrics.Space.s1
    static let s2: CGFloat = DesignMetrics.Space.s2
    static let s3: CGFloat = DesignMetrics.Space.s3
    static let s4: CGFloat = DesignMetrics.Space.s4
    static let s5: CGFloat = DesignMetrics.Space.s5
    static let s6: CGFloat = DesignMetrics.Space.s6
    static let s7: CGFloat = DesignMetrics.Space.s7
    static let s8: CGFloat = DesignMetrics.Space.s8
    static let s10: CGFloat = DesignMetrics.Space.s10
    static let s12: CGFloat = DesignMetrics.Space.s12
    static let s14: CGFloat = DesignMetrics.Space.s14
    static let s16: CGFloat = DesignMetrics.Space.s16
    /// The phone side gutter.
    static let gutter: CGFloat = DesignMetrics.Space.gutter
    /// Headings sit at 22 on a phone: 6 inside the gutter.
    static let gutterTitle: CGFloat = DesignMetrics.Space.gutterTitle
    /// The iPad main column's maximum width.
    static let contentMax: CGFloat = DesignMetrics.Space.contentMax

    /// The iPad page's side padding: 4% of the detail column's width, 16 to 48.
    static func mainPad(width: CGFloat) -> CGFloat { DesignMetrics.Space.mainPad(width: width) }
}

/// Heights, targets and fixed sizes (§5.3). A control with words takes its
/// height as a minimum, so it grows with the text.
nonisolated enum Size {
    /// The minimum hit target, everywhere.
    static let target: CGFloat = DesignMetrics.Size.target
    /// The primary button.
    static let buttonH: CGFloat = DesignMetrics.Size.buttonH
    /// The primary button in an iPad panel.
    static let buttonHPanel: CGFloat = DesignMetrics.Size.buttonHPanel
    /// Header and row buttons.
    static let buttonHSmall: CGFloat = DesignMetrics.Size.buttonHSmall
    /// A text field, a page-side pick, the segmented track, a toast.
    static let fieldH: CGFloat = DesignMetrics.Size.fieldH
    /// A list row without a subtitle.
    static let rowHMin: CGFloat = DesignMetrics.Size.rowHMin
    /// A list row with one.
    static let rowH: CGFloat = DesignMetrics.Size.rowH
    /// A chip.
    static let chipH: CGFloat = DesignMetrics.Size.chipH
    /// A ledger cell.
    static let cell: CGFloat = DesignMetrics.Size.cell
    /// A colour swatch.
    static let swatch: CGFloat = DesignMetrics.Size.swatch
    /// A checkbox's box.
    static let checkbox: CGFloat = DesignMetrics.Size.checkbox
    /// The usual avatar; also 32, 36, 44, 60 and 76.
    static let avatar: CGFloat = DesignMetrics.Size.avatar
    /// The usual icon.
    static let icon: CGFloat = DesignMetrics.Size.icon
    /// The web's tab bar over a safe area's bottom inset: its row of tabs and
    /// what is under them. The native `TabView` decides its own; place a toast
    /// by the safe area instead.
    static func tabbarH(safeBottom: CGFloat) -> CGFloat { DesignMetrics.Size.tabbarH(safeBottom: safeBottom) }
    /// The iPad's sidebar column.
    static let sidebarW: CGFloat = DesignMetrics.Size.sidebarW
    /// The sidebar column's range (00 §5).
    static let sidebarWMin: CGFloat = DesignMetrics.Size.sidebarWMin
    static let sidebarWMax: CGFloat = DesignMetrics.Size.sidebarWMax
    /// The iPad's right-hand rail, and its range.
    static let railW: CGFloat = DesignMetrics.Size.railW
    static let railWMin: CGFloat = DesignMetrics.Size.railWMin
    static let railWMax: CGFloat = DesignMetrics.Size.railWMax
    /// The iPad's inspector.
    static let inspectorW: CGFloat = DesignMetrics.Size.inspectorW
    /// The iPad check-in's side columns.
    static let focusColW: CGFloat = DesignMetrics.Size.focusColW
    /// A dialog on iPad.
    static let dialogMax: CGFloat = DesignMetrics.Size.dialogMax
    /// How far a box that scrolls inside a page fades in at an edge hiding
    /// more (§6.5).
    static let fadeEdge: CGFloat = DesignMetrics.fadeEdge
    /// The fade rising from a bar the page runs on under.
    static let fadeFoot: CGFloat = DesignMetrics.fadeFoot

    // The literal sizes §5.3 names.
    static let startButton: CGFloat = DesignMetrics.Size.startButton
    static let cardFootButton: CGFloat = DesignMetrics.Size.cardFootButton
    static let cardNudge: CGFloat = DesignMetrics.Size.cardNudge
    static let pageNudge: CGFloat = DesignMetrics.Size.pageNudge
    static let stepperNudge: CGFloat = DesignMetrics.Size.stepperNudge
    static let ratingAnswer: CGFloat = DesignMetrics.Size.ratingAnswer
    static let ratingAnswerPage: CGFloat = DesignMetrics.Size.ratingAnswerPage
    static let yesNoAnswer: CGFloat = DesignMetrics.Size.yesNoAnswer
    static let yesNoAnswerPage: CGFloat = DesignMetrics.Size.yesNoAnswerPage
    static let trackerRowH: CGFloat = DesignMetrics.Size.trackerRowH
    static let trackerRowActionW: CGFloat = DesignMetrics.Size.trackerRowActionW
    static let trackerRowActionWideW: CGFloat = DesignMetrics.Size.trackerRowActionWideW
    static let trackerRowActionH: CGFloat = DesignMetrics.Size.trackerRowActionH
    static let disclosureRowH: CGFloat = DesignMetrics.Size.disclosureRowH
    static let choiceRowH: CGFloat = DesignMetrics.Size.choiceRowH
    static let choiceTileH: CGFloat = DesignMetrics.Size.choiceTileH
    static let checkboxRowH: CGFloat = DesignMetrics.Size.checkboxRowH
    static let stepRowH: CGFloat = DesignMetrics.Size.stepRowH
    static let stepDisc: CGFloat = DesignMetrics.Size.stepDisc
    static let undoStripH: CGFloat = DesignMetrics.Size.undoStripH
    static let undoStripHPad: CGFloat = DesignMetrics.Size.undoStripHPad
    static let progressSegmentH: CGFloat = DesignMetrics.Size.progressSegmentH
    static let progressSegmentHPad: CGFloat = DesignMetrics.Size.progressSegmentHPad
    /// Ring's own size, and on an iPhone's tile.
    static let ring: CGFloat = DesignMetrics.Size.ring
    static let ringPhoneTile: CGFloat = DesignMetrics.Size.ringPhoneTile
    /// The ring's drawing: an 80 box, radius 33, stroke 8.
    static let ringBox: CGFloat = DesignMetrics.Size.ringBox
    static let ringRadius: CGFloat = DesignMetrics.Size.ringRadius
    static let ringStroke: CGFloat = DesignMetrics.Size.ringStroke
    static let queueDot: CGFloat = DesignMetrics.Size.queueDot
    static let ledgerDot: CGFloat = DesignMetrics.Size.ledgerDot
    static let streakDot: CGFloat = DesignMetrics.Size.streakDot
    /// IconButton's middle size.
    static let iconButton: CGFloat = DesignMetrics.Size.iconButton
    static let grabberW: CGFloat = DesignMetrics.Size.grabberW
    static let grabberH: CGFloat = DesignMetrics.Size.grabberH
    /// `ProgressBar`'s mark: 2 wide, reaching 4 past the bar's top and
    /// bottom, with a 1.5 ring.
    static let progressMarkW: CGFloat = DesignMetrics.Size.progressMarkW
    static let progressMarkReach: CGFloat = DesignMetrics.Size.progressMarkReach
    static let progressMarkRing: CGFloat = DesignMetrics.Size.progressMarkRing
    /// `StarRating`: five boxes, a star and the padding round it.
    static let starBox: CGFloat = DesignMetrics.Size.starBox
    static let star: CGFloat = DesignMetrics.Size.star
    static let starPad: CGFloat = DesignMetrics.Size.starPad
    static let starBoxSmall: CGFloat = DesignMetrics.Size.starBoxSmall
    static let starSmall: CGFloat = DesignMetrics.Size.starSmall
    static let starPadSmall: CGFloat = DesignMetrics.Size.starPadSmall
}

// MARK: - Motion

/// How long things take and how they move (§5.5). Every one of the app's own
/// movements asks Reduce Motion first, with `.reduced(_:)` or `.unless(_:)`;
/// the system's (a push, a sheet, a cover) ask for themselves and are never
/// re-timed.
///
///     withAnimation(Motion.card.reduced(reduceMotion)) { index += 1 }
nonisolated enum Motion {
    /// The next check-in card; the undo strip's words.
    static let card = easeOut(DesignMetrics.Duration.card)
    /// A toast rises, a strip makes room.
    static let sheet = easeOut(DesignMetrics.Duration.sheet)
    /// A custom overlay rises, and goes back down. A system sheet times its own.
    static let rise = settle(DesignMetrics.Duration.rise)
    static let sink = settle(DesignMetrics.Duration.sink)
    /// A flow's next step, a bar's moving fill.
    static let step = settle(DesignMetrics.Duration.step)
    /// Another place on iPad: a crossfade.
    static let tab = easeInOut(DesignMetrics.Duration.tab)
    /// The splash gives way to the app: a crossfade.
    static let reveal = easeInOut(DesignMetrics.Duration.reveal)
    /// What a slide becomes under Reduce Motion; opacity only.
    static let fade = Animation.easeOut(duration: DesignMetrics.Duration.fade)
    /// Press and hover feedback, a segment's colour, a chevron turning.
    static let quick = easeOut(DesignMetrics.Duration.quick)

    /// `--ease-out`.
    static func easeOut(_ seconds: Double) -> Animation { timing(.easeOut, seconds) }
    /// `--ease-in-out`.
    static func easeInOut(_ seconds: Double) -> Animation { timing(.easeInOut, seconds) }
    /// `--ease-settle`: fast, then a long soft stop.
    static func settle(_ seconds: Double) -> Animation { timing(.settle, seconds) }

    private static func timing(_ c: DesignMetrics.Curve, _ seconds: Double) -> Animation {
        .timingCurve(c.x1, c.y1, c.x2, c.y2, duration: seconds)
    }

    /// How far a card and a step slide, and a toast rises.
    static let cardSlide: CGFloat = 48
    static let stepSlide: CGFloat = 32
    static let toastRise: CGFloat = 12
    static let toastSink: CGFloat = DesignMetrics.toastSink
    static let stripRise: CGFloat = DesignMetrics.stripRise
}

extension DesignMetrics.Curve {
    /// The curve as a keyframe takes it.
    nonisolated var unitCurve: UnitCurve {
        .bezier(startControlPoint: UnitPoint(x: x1, y: y1), endControlPoint: UnitPoint(x: x2, y: y2))
    }
}

extension Animation {
    /// The 120 ms fade under Reduce Motion: for a slide that a fade replaces.
    nonisolated func reduced(_ reduceMotion: Bool) -> Animation { reduceMotion ? Motion.fade : self }

    /// Nothing under Reduce Motion: for a movement that then jumps (a flow's
    /// step, a place's crossfade, a bar's fill).
    nonisolated func unless(_ reduceMotion: Bool) -> Animation? { reduceMotion ? nil : self }
}

extension AnyTransition {
    /// The next check-in card, in from the trailing edge, or from the leading
    /// one going back. The card that leaves fades. Under Reduce Motion use
    /// `.opacity`:
    ///
    ///     .transition(reduceMotion ? .opacity : .cardSlide(edge))
    nonisolated static func cardSlide(_ edge: Edge) -> AnyTransition {
        .asymmetric(
            insertion: .offset(x: edge == .trailing ? Motion.cardSlide : -Motion.cardSlide)
                .combined(with: .opacity),
            removal: .opacity)
    }

    /// A flow's step: the old one leaves the other way in 60% of the time, the
    /// new one follows a moment behind it. `.trailing` goes forward. Key the
    /// content by `.id(step)`, and under Reduce Motion use `.identity` and
    /// `Motion.step.unless(reduceMotion)`.
    nonisolated static func stepSlide(_ edge: Edge) -> AnyTransition {
        let distance = edge == .trailing ? Motion.stepSlide : -Motion.stepSlide
        let seconds = DesignMetrics.Duration.step
        return .asymmetric(
            insertion: .offset(x: distance).combined(with: .opacity)
                .animation(Motion.settle(seconds).delay(seconds * 0.15)),
            removal: .offset(x: -distance).combined(with: .opacity)
                .animation(Motion.settle(seconds * 0.6)))
    }
}

extension View {
    /// Rolls a number's digits as its value changes (a count, an amount being
    /// dragged); under Reduce Motion it just changes.
    func rollsNumber(_ value: Double) -> some View { modifier(NumberRoll(value: value)) }
}

private struct NumberRoll: ViewModifier {
    let value: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.contentTransition(reduceMotion ? .identity : .numericText(value: value))
    }
}
