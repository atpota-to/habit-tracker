// A daily count against its target, "5/8" (docs/ios/port/10-design-system.md
// §9.8; the web's `charts/Ring.jsx`). Artboards D5 and DD3, "Water".

import SwiftUI
import TrackerKit

struct Ring: View {
    private let value: Double
    private let max: Double
    private let size: CGFloat
    private let centre: AnyView?
    private let label: String?
    private let unit: String?
    @Environment(\.trackerLabel) private var trackerLabel
    @Environment(\.locale) private var locale

    /// - Parameters:
    ///   - size: Across; the drawing keeps its proportions, and gives way
    ///     where it is offered less, beside a tile's plus on a zoomed phone.
    ///   - centre: What stands in the middle instead of "5/8".
    ///   - label: What it says; "5 of 8 glasses today" when `nil`.
    ///   - unit: What is counted there.
    init(
        value: Double, max: Double, size: CGFloat = Size.ring, centre: AnyView? = nil, label: String? = nil,
        unit: String? = nil
    ) {
        self.value = value
        self.max = max
        self.size = size
        self.centre = centre
        self.label = label
        self.unit = unit
    }

    var body: some View {
        RingBox(size: size) {
            GeometryReader { box in drawing(box.size.width) }
        }
        .chartElement(label ?? A11yText.ringText(value: value, max: max, unit: unit, locale: locale))
    }

    private func drawing(_ size: CGFloat) -> some View {
        let scale = size / Size.ringBox
        let across = Size.ringRadius * 2 * scale
        let line = Size.ringStroke * scale
        let filled = RingGeometry.fraction(value: value, max: max)
        return ZStack {
            Circle().stroke(trackerLabel.palette.soft, lineWidth: line).frame(width: across, height: across)
            // A round cap would draw a dot for nothing.
            if filled > 0 {
                Circle().trim(from: 0, to: filled)
                    .stroke(trackerLabel.palette.mark, style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: across, height: across)
            }
            (centre ?? AnyView(count))
                // The hole, less a hair each side.
                .frame(maxWidth: across - line - 4 * scale)
        }
        .frame(width: size, height: size)
    }

    /// The ring never grows, so the count in it stops at the largest ordinary
    /// text size and shrinks to fit from there.
    private var count: some View {
        let done = Text(verbatim: JSFormat.formatFixed(value, 6, trim: true, locale: locale))
            .font(TypeRole.ringValue.font()).foregroundStyle(Palette.ink)
        let target = Text(verbatim: "/\(JSFormat.formatFixed(max, 6, trim: true, locale: locale))")
            .font(TypeRole.ringTarget.font()).foregroundStyle(trackerLabel.palette.ink)
        return Text("\(done)\(target)")
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .dynamicTypeSize(...DynamicTypeSize.largestForFigures)
    }
}

/// A square of the size asked for, or of the width there is.
nonisolated private struct RingBox: Layout {
    let size: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        // Under half its size its figure couldn't be read.
        let side = max(min(size, proposal.width ?? size), size / 2)
        return CGSize(width: side, height: side)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

#Preview("Ring") {
    HStack(spacing: Space.s4) {
        Ring(value: 0, max: 8)
        Ring(value: 5, max: 8)
        Ring(value: 8, max: 8, size: Size.ringPhoneTile)
    }
    .padding().background(TrackerLabel.slate.palette.tint, in: .rounded(Radius.card))
    .trackerLabel(.slate)
    .padding()
}

#Preview("Ring, dark, large text") {
    Ring(value: 2.5, max: 12)
        .padding().background(TrackerLabel.slate.palette.tint, in: .rounded(Radius.card))
        .trackerLabel(.slate)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility5)
}
