// A workout's route as one line in its tracker's colour, a ring where it
// starts and a dot where it ends (docs/ios/port/10-design-system.md §9.8; the
// web's `charts/RouteLine.jsx`). There is no map under it and nothing is
// fetched (C-198): it draws the points it is given and knows no places.

import SwiftUI
import TrackerKit

struct RouteLine: View {
    typealias Size = RouteLineLayout.Size
    typealias Align = RouteLineLayout.Align

    /// What the line is drawn on.
    enum Tone {
        /// A tile's tint.
        case tint
        /// A page, a panel or a card; its colour is the environment's
        /// `routeHole`.
        case surface
        /// A tracker's solid.
        case solid
    }

    private let points: [CGPoint]
    private let start: CGPoint?
    private let end: CGPoint?
    private let viewBox: CGSize
    private let label: String?
    private let size: Size
    private let tone: Tone
    private let align: Align
    private let color: TrackerLabel?

    /// - Parameters:
    ///   - points: The route's `RouteProjection.points`, y down.
    ///   - start: Where the ring stands; `nil` leaves it out, as `end` does the
    ///     dot.
    ///   - viewBox: The projection's `width` and `height`, never its `box`.
    ///   - label: Its name ("Route of the run on Saturday, 10.2 km"); "Route"
    ///     when there is none.
    ///   - size: `.sm` is a fixed thumbnail, `.md` and `.lg` take the width
    ///     they are given.
    ///   - align: Where the drawing stands in a wider box.
    ///   - color: The tracker's, unless something round it sets it.
    init(
        points: [CGPoint], start: CGPoint?, end: CGPoint?, viewBox: CGSize, label: String?, size: Size = .md,
        tone: Tone = .surface, align: Align = .center, color: TrackerLabel? = nil
    ) {
        self.points = points
        self.start = start
        self.end = end
        self.viewBox = viewBox
        self.label = label
        self.size = size
        self.tone = tone
        self.align = align
        self.color = color
    }

    var body: some View {
        let words = A11yText.routeName(label)
        RoutePicture(points: points, start: start, end: end, frame: frame, size: size, tone: tone)
            // Never clipped: a mark at the edge may reach past the box.
            .frame(width: RouteLineLayout.width(size).map { CGFloat($0) }, height: RouteLineLayout.height(size))
            .chartElement(words)
            .trackerLabel(color)
    }

    private var frame: RouteFrame { RouteFrame(viewBox: viewBox, align: align) }
}

private struct RoutePicture: View {
    let points: [CGPoint]
    let start: CGPoint?
    let end: CGPoint?
    let frame: RouteFrame
    let size: RouteLineLayout.Size
    let tone: RouteLine.Tone
    @Environment(\.trackerLabel) private var label
    @Environment(\.routeHole) private var routeHole

    var body: some View {
        let width = RouteLineLayout.lineWidth(size)
        let radius = RouteLineLayout.markRadius(size)
        let together = RouteLineLayout.together(start: start.map(\.routePoint), end: end.map(\.routePoint), radius: radius)
        let line = tone == .solid ? label.palette.onSolid : label.palette.mark
        ZStack {
            RoutePath(points: points, frame: frame)
                .stroke(line, style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            if let end, !together {
                RouteMark(centre: end, radius: RouteLineLayout.endRadius(radius, together: false), frame: frame)
                    .fill(line)
            }
            if let start {
                let ring = RouteMark(centre: start, radius: radius, frame: frame)
                ring.fill(hole)
                ring.stroke(line, lineWidth: width)
                // A loop kept whole ends where it started: the dot inside the
                // ring, so both still show.
                if together {
                    RouteMark(centre: start, radius: RouteLineLayout.endRadius(radius, together: true), frame: frame)
                        .fill(line)
                }
            }
        }
    }

    private var hole: Color {
        switch tone {
        case .tint: label.palette.tint
        case .surface: routeHole.color
        case .solid: label.palette.solid
        }
    }
}

// MARK: - Shapes

/// The projection's box fitted into the view's, its proportions kept. The
/// paths are built in the view's own points, so a stroke is as wide at every
/// scale.
nonisolated struct RouteFrame: Hashable, Sendable {
    /// The projection's `width` and `height`.
    var viewBox: CGSize
    var align = RouteLineLayout.Align.center

    func place(_ point: CGPoint, in rect: CGRect) -> CGPoint {
        let at = fit(in: rect).place(point.routePoint)
        return CGPoint(x: rect.minX + at.x, y: rect.minY + at.y)
    }

    func scale(in rect: CGRect) -> CGFloat { fit(in: rect).scale }

    func place(_ points: [CGPoint], in rect: CGRect) -> [CGPoint] {
        let fit = fit(in: rect)
        return points.map {
            let at = fit.place($0.routePoint)
            return CGPoint(x: rect.minX + at.x, y: rect.minY + at.y)
        }
    }

    private func fit(in rect: CGRect) -> RouteLineLayout.Fit {
        RouteLineLayout.fit(
            viewBox: ChartSize(width: viewBox.width, height: viewBox.height),
            box: ChartSize(width: rect.width, height: rect.height), align: align)
    }
}

/// The route as one open path.
nonisolated struct RoutePath: Shape {
    let points: [CGPoint]
    let frame: RouteFrame

    func path(in rect: CGRect) -> Path {
        var path = Path()
        if points.count > 1 { path.addLines(frame.place(points, in: rect)) }
        return path
    }
}

/// A mark's circle, its radius in the projection's units.
nonisolated struct RouteMark: Shape {
    let centre: CGPoint
    let radius: Double
    let frame: RouteFrame

    func path(in rect: CGRect) -> Path {
        let at = frame.place(centre, in: rect)
        let r = radius * frame.scale(in: rect)
        return Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: r * 2, height: r * 2))
    }
}

extension CGPoint {
    nonisolated fileprivate var routePoint: RouteProjection.Point { RouteProjection.Point(x: x, y: y) }
}

#Preview("RouteLine") {
    let line = (0...60).map { i in
        let a = Double(i) / 60 * 5.4 + 0.5
        return CGPoint(x: 80 + 60 * cos(a) * (1 + 0.15 * sin(3 * a)), y: 50 + 38 * sin(a))
    }
    let box = CGSize(width: 160, height: 100)
    VStack(spacing: Space.s4) {
        RouteLine(points: line, start: line.first, end: line.last, viewBox: box, label: nil, tone: .tint)
            .padding().background(TrackerLabel.brick.palette.tint, in: .rounded(Radius.card))
        RouteLine(points: line, start: line.first, end: line.last, viewBox: box, label: nil, size: .lg)
        HStack {
            RouteLine(points: line, start: line.first, end: line.last, viewBox: box, label: nil, size: .sm)
            RouteLine(points: line + [line[0]], start: line.first, end: line.first, viewBox: box, label: nil, size: .sm)
        }
        RouteLine(points: line, start: line.first, end: line.last, viewBox: box, label: nil, tone: .solid, align: .end)
            .padding().background(TrackerLabel.brick.palette.solid, in: .rounded(Radius.card))
    }
    .trackerLabel(.brick)
    .padding()
    .background(Palette.page)
}

#Preview("RouteLine, dark") {
    let line = [CGPoint(x: 10, y: 90), CGPoint(x: 40, y: 20), CGPoint(x: 90, y: 60), CGPoint(x: 150, y: 10)]
    RouteLine(points: line, start: line.first, end: line.last, viewBox: CGSize(width: 160, height: 100), label: nil)
        .trackerLabel(.moss)
        .padding().background(Palette.page)
        .preferredColorScheme(.dark)
}
