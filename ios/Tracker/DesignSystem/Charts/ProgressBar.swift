// A linear bar toward a goal (docs/ios/port/10-design-system.md §9.8; the
// web's `ProgressBar.jsx`). Artboards D6's hero, DD3's inspector, D16's level.

import SwiftUI
import TrackerKit

struct ProgressBar: View {
    enum Tone {
        /// The tracker's solid on its tint: a page, a panel.
        case label
        /// Ink on grey: the level.
        case ink
        /// On a tracker's solid.
        case onSolid
        /// On a tile, whose ground is the tint `label` would vanish into.
        case tint
    }

    enum Size { case sm, md }

    private let fraction: Double
    private let tone: Tone
    private let size: Size
    private let label: String?
    private let valueText: String?
    private let mark: Double?
    @Environment(\.trackerLabel) private var trackerLabel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameters:
    ///   - label: What it measures, for a bar whose figures aren't printed
    ///     beside it. Without one VoiceOver skips it.
    ///   - valueText: How far, in words ("14.1 of 20 km"); a percentage when
    ///     `nil`.
    ///   - mark: Where the pace toward a goal's date stands today, as a share of
    ///     the bar. The words beside the bar say it.
    init(
        value: Double, max: Double = 1, tone: Tone = .label, size: Size = .md, label: String? = nil,
        valueText: String? = nil, mark: Double? = nil
    ) {
        fraction = ProgressBarGeometry.fill(value: value, max: max)
        self.tone = tone
        self.size = size
        self.label = label
        self.valueText = valueText
        self.mark = ProgressBarGeometry.mark(mark)
    }

    var body: some View {
        let height: CGFloat = size == .sm ? 8 : 10
        let track = RoundedRectangle.rounded(size == .sm ? Radius.progressBarSmall : Radius.progressBar)
        track.fill(colours.track)
            .overlay { fill }
            // The fill's near end keeps the track's corner, however short it is.
            .clipShape(track)
            .overlay {
                if let mark {
                    ProgressTick(at: mark, part: .ring).fill(colours.tickRing)
                    ProgressTick(at: mark, part: .tick).fill(colours.tick)
                }
            }
            .frame(height: height)
            .modifier(ProgressElement(label: label, value: valueText ?? percent))
    }

    @ViewBuilder private var fill: some View {
        let shape = BarFill(fraction: fraction, radius: size == .sm ? Radius.progressBarSmall : Radius.progressBar)
        Group {
            if tone == .label {
                shape.fill(colours.fill).solidRing(in: shape)
            } else {
                shape.fill(colours.fill)
            }
        }
        // Nothing to move from on the first draw, so a bar never fills up on
        // arrival.
        .animation(Motion.step.unless(reduceMotion), value: fraction)
    }

    private var colours: (track: Color, fill: Color, tick: Color, tickRing: Color) {
        let palette = trackerLabel.palette
        return switch tone {
        case .label: (palette.tint, palette.solid, Palette.ink, Palette.page)
        case .ink: (Palette.lineStrong, Palette.ink, Palette.ink, Palette.page)
        case .onSolid: (palette.onSolid.opacity(0.25), palette.onSolid, palette.onSolid, palette.solid)
        case .tint: (palette.soft, palette.mark, palette.inkDeep, palette.tint)
        }
    }

    private var percent: String { "\(jsNumberString(jsRound(fraction * 100)))%" }
}

/// One element with its name and how far, or none at all.
private struct ProgressElement: ViewModifier {
    let label: String?
    let value: String

    func body(content: Content) -> some View {
        if let label {
            content
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: label))
                .accessibilityValue(Text(verbatim: value))
        } else {
            content.accessibilityHidden(true)
        }
    }
}

// MARK: - Shapes

/// The part of a bar that is filled, from its leading end: a shape, so that a
/// change of value moves the fill and the ring round it as one.
nonisolated struct BarFill: InsettableShape {
    /// 0 to 1.
    var fraction: Double
    var radius: CGFloat
    /// The least it is wide when there is anything to show.
    var least: CGFloat = 0
    private var inset: CGFloat = 0

    init(fraction: Double, radius: CGFloat, least: CGFloat = 0) {
        self.fraction = fraction
        self.radius = radius
        self.least = least
    }

    var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard fraction > 0 else { return Path() }
        let filled = CGRect(
            x: rect.minX, y: rect.minY, width: max(rect.width * fraction, least), height: rect.height
        ).insetBy(dx: inset, dy: inset)
        guard filled.width > 0, filled.height > 0 else { return Path() }
        return Path(
            roundedRect: filled, cornerRadius: min(radius - inset, filled.width / 2, filled.height / 2),
            style: .continuous)
    }

    func inset(by amount: CGFloat) -> BarFill {
        var shape = self
        shape.inset += amount
        return shape
    }
}

/// The tick at the pace's place, reaching past the bar above and below. It has
/// nothing to animate: it moves to a new place at once.
nonisolated private struct ProgressTick: Shape {
    enum Part { case tick, ring }

    let at: Double
    let part: Part

    func path(in rect: CGRect) -> Path {
        let grown = part == .ring ? Size.progressMarkRing : 0
        let tick = CGRect(
            x: rect.minX + rect.width * at - Size.progressMarkW / 2, y: rect.minY - Size.progressMarkReach,
            width: Size.progressMarkW, height: rect.height + Size.progressMarkReach * 2
        ).insetBy(dx: -grown, dy: -grown)
        return Path(roundedRect: tick, cornerRadius: Size.progressMarkW / 2 + grown)
    }
}

#Preview("ProgressBar") {
    @Previewable @State var run = 14.1
    VStack(alignment: .leading, spacing: Space.s6) {
        ProgressBar(value: run, max: 20, label: "Run this week", valueText: "14.1 of 20 km")
        ProgressBar(value: run, max: 20, mark: 0.7)
        ProgressBar(value: 62, max: 100, tone: .ink, size: .sm)
        ProgressBar(value: run, max: 20, tone: .tint, mark: 0.42)
            .padding().background(TrackerLabel.brick.palette.tint, in: .rounded(Radius.card))
        ProgressBar(value: run, max: 20, tone: .onSolid, mark: 0.42)
            .padding().background(TrackerLabel.brick.palette.solid, in: .rounded(Radius.card))
        Button("Log 3 km") { run = run > 17 ? 2 : run + 3 }
    }
    .trackerLabel(.brick)
    .padding()
}

#Preview("ProgressBar, dark") {
    ProgressBar(value: 19, max: 24, mark: 0.7).trackerLabel(.mustard).padding().preferredColorScheme(.dark)
}
