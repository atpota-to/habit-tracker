// A workout's route drawn as a line (docs/ios/port/12-screens-trackers.md
// §7.12; `src/screens/shared/RouteFigure.jsx`): the stored polyline, projected
// into the size's box and drawn by `RouteLine` in the tracker's colour. No map,
// and nothing is fetched (C-198). Which route someone may see is the caller's
// (`FieldPrivacy.routeOf` for the owner, `broadcastRoute` for anyone else).
//
//     RouteFigureView(polyline: route.polyline, tracker: tracker, label: "Route of the run on Saturday, 10.2 km", size: .lg)

import SwiftUI
import TrackerKit

struct RouteFigureView: View {
    private let polyline: String?
    private let color: TrackerLabel?
    private let label: String?
    private let size: RouteLine.Size
    private let tone: RouteLine.Tone
    private let align: RouteLine.Align

    /// It draws nothing when the line has fewer than two points.
    ///
    /// - Parameters:
    ///   - tracker: Its colour is the line's.
    ///   - color: Wins over the tracker's. With neither, the line takes the
    ///     colour round it (a tile's).
    ///   - label: What VoiceOver calls it; "Route" without one.
    ///   - align: `.end` stands the drawing against its box's trailing edge:
    ///     the check-in summary's thumbnail, flush with the reading over it.
    init(
        polyline: String?, tracker: TrackerRef? = nil, color: TrackerLabel? = nil, label: String?,
        size: RouteLine.Size = .md, tone: RouteLine.Tone = .surface, align: RouteLine.Align = .center
    ) {
        self.polyline = polyline
        self.color = color ?? tracker.map { TrackerLabels.colorIdOf($0.tracker.color) }
        self.label = label
        self.size = size
        self.tone = tone
        self.align = align
    }

    var body: some View {
        if let route = Self.projection(polyline, size: size, align: align) {
            RouteLine(
                points: route.points.map { CGPoint(x: $0.x, y: $0.y) }, start: CGPoint(x: route.start.x, y: route.start.y),
                end: CGPoint(x: route.end.x, y: route.end.y), viewBox: CGSize(width: route.width, height: route.height),
                label: label, size: size, tone: tone, align: align, color: color)
        }
    }

    /// The box each size projects into, near the one `RouteLine` gives it, so a
    /// mark's radius reads close to its points; the padding keeps the marks in.
    nonisolated private static func box(_ size: RouteLine.Size) -> (width: Double, height: Double, pad: Double) {
        switch size {
        case .sm: (64, 48, 5)
        case .md: (160, 100, 7)
        case .lg: (320, 180, 10)
        }
    }

    nonisolated static func projection(_ polyline: String?, size: RouteLine.Size, align: RouteLine.Align) -> RouteProjection? {
        let points = WorkoutRoute.decodePolyline(polyline)
        guard points.count >= 2 else { return nil }
        let box = box(size)
        guard let route = WorkoutRoute.projectRoute(points, width: box.width, height: box.height, pad: box.pad) else { return nil }
        guard align == .end else { return route }
        // Again, into a box as wide as the drawing, at the same scale.
        let width = min(box.width, route.box.width.rounded(.up) + 2 * box.pad)
        return WorkoutRoute.projectRoute(points, width: width, height: box.height, pad: box.pad) ?? route
    }
}
