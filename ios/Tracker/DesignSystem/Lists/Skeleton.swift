// Blocks where words are coming (docs/ios/port/10-design-system.md §9.6; the
// web's `Skeleton.jsx`). VoiceOver skips the blocks; the `LoadingRegion` round
// them says once that something is loading.

import SwiftUI
import TrackerKit

/// How wide a block is: points, or a share of the line.
nonisolated enum SkeletonWidth: Sendable, Hashable, ExpressibleByIntegerLiteral, ExpressibleByFloatLiteral {
    case points(CGFloat)
    case share(CGFloat)

    /// The whole line.
    static let full = SkeletonWidth.share(1)

    init(integerLiteral value: Int) { self = .points(CGFloat(value)) }
    init(floatLiteral value: Double) { self = .points(value) }
}

/// One block, with a faint sweep across it, still under Reduce Motion.
struct SkeletonBlock: View {
    private let width: SkeletonWidth
    private let height: CGFloat
    private let radius: CGFloat
    private let circle: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.surfaceTone) private var surface
    @Environment(\.trackerLabel) private var label

    /// - Parameter circle: Round, as wide as it is high.
    init(width: SkeletonWidth = .full, height: CGFloat = 14, radius: CGFloat = Radius.skeleton, circle: Bool = false) {
        self.width = circle ? .points(height) : width
        self.height = height
        self.radius = circle ? height / 2 : radius
        self.circle = circle
    }

    var body: some View {
        Group {
            switch width {
            case .points(let points): block.frame(width: points)
            case .share(let share): block.modifier(ShareOfLine(share: share))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    private var block: some View {
        let shape: RoundedRectangle = .rounded(radius)
        // On a solid, its glass: the page's grey would be a patch on the colour.
        return shape.fill(surface == .solid ? label.palette.glass : Palette.fill2)
            .overlay { if !reduceMotion { SkeletonSweep() } }
            .clipShape(shape)
    }
}

/// As wide as a share of what the line offers, from its leading edge.
private struct ShareOfLine: ViewModifier {
    let share: CGFloat

    func body(content: Content) -> some View {
        ShareLayout(share: share) { content }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private nonisolated struct ShareLayout: Layout {
        let share: CGFloat

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            let size = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 100, height: 0))
            return CGSize(width: size.width * share, height: size.height)
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            for subview in subviews { subview.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size)) }
        }
    }
}

/// The ink at 6%, left to right and again: darker in light, lighter in dark.
private struct SkeletonSweep: View {
    var body: some View {
        GeometryReader { block in
            LinearGradient(
                colors: [Palette.ink.opacity(0), Palette.ink.opacity(0.06), Palette.ink.opacity(0)],
                startPoint: .leading, endPoint: .trailing
            )
            .phaseAnimator([false, true]) { band, isAcross in
                band.offset(x: isAcross ? block.size.width : -block.size.width)
            } animation: { isAcross in
                isAcross ? .easeInOut(duration: 1.4) : .linear(duration: 0)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Lines of words: the last is shorter.
struct SkeletonText: View {
    private let widths: [SkeletonWidth]

    init(lines: Int = 2, widths: [SkeletonWidth]? = nil) {
        self.widths = widths ?? (0..<max(lines, 0)).map { $0 == lines - 1 && lines > 1 ? .share(0.6) : .full }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            ForEach(Array(widths.enumerated()), id: \.offset) { SkeletonBlock(width: $0.element, height: 12) }
        }
    }
}

/// A `ListRow`'s shape: an icon, a title and what is under it.
struct SkeletonRow: View {
    private let subtitle: Bool

    init(subtitle: Bool = true) { self.subtitle = subtitle }

    var body: some View {
        HStack(spacing: Space.s3) {
            SkeletonBlock(width: 40, height: 40, radius: Radius.segment)
            VStack(alignment: .leading, spacing: Space.s2) {
                SkeletonBlock(width: .share(0.55))
                if subtitle { SkeletonBlock(width: .share(0.35), height: 12) }
            }
        }
        .padding(.horizontal, 6)
        .frame(minHeight: Size.rowH)
    }
}

/// Round the blocks of what is loading. VoiceOver says its label once, and can
/// find it there until the words come.
struct LoadingRegion<Blocks: View>: View {
    private let label: String
    private let blocks: Blocks

    init(label: String = DesignStrings.loading, @ViewBuilder blocks: () -> Blocks) {
        self.label = label
        self.blocks = blocks()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { blocks }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: label))
            .saysOnAppear(label)
    }
}

#Preview("Skeleton") {
    LoadingRegion(label: "Loading trackers") {
        VStack(alignment: .leading, spacing: Space.s6) {
            SkeletonBlock(width: 120, height: 24)
            SkeletonText(lines: 3)
            SkeletonRow()
            SkeletonRow(subtitle: false)
            SkeletonBlock(height: 60, circle: true)
        }
    }
    .padding(Space.gutter)
    .background(Palette.page)
}

#Preview("Skeleton, dark") {
    LoadingRegion { SkeletonRow() }
        .padding(Space.gutter)
        .background(Palette.page)
        .preferredColorScheme(.dark)
}
