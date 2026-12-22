// What several screens share (docs/ios/port/12-screens-trackers.md §1.5, §7.12;
// 11-screens-home-checkin.md §13): a route's box, as `RouteFigure.jsx` works it
// out, and the cards at the sizes people read.

import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct RouteFigureTests {
    /// `RouteFigure.jsx`'s geometry over the web's own `route.js`: width, height,
    /// the start, the end.
    nonisolated static let boxes: [(String, RouteLine.Size, RouteLine.Align, [Double])] = [
        ("_riyH~lVo}@fE_|BwQozDnK", .sm, .center, [64, 48, 31.8, 43, 31.8, 5]),
        ("_riyH~lVo}@fE_|BwQozDnK", .sm, .end, [12, 48, 5.8, 43, 5.8, 5]),
        ("_riyH~lVo}@fE_|BwQozDnK", .md, .center, [160, 100, 79.6, 93, 79.6, 7]),
        ("_riyH~lVo}@fE_|BwQozDnK", .md, .end, [17, 100, 8.1, 93, 8.1, 7]),
        ("_riyH~lVo}@fE_|BwQozDnK", .lg, .center, [320, 180, 159.2, 170, 159.2, 10]),
        ("_riyH~lVo}@fE_|BwQozDnK", .lg, .end, [25, 180, 11.7, 170, 11.7, 10]),
        ("_flwF~btbMg^_|B~WozDwQ_yF", .sm, .center, [64, 48, 5, 26, 59, 22.8]),
        ("_flwF~btbMg^_|B~WozDwQ_yF", .sm, .end, [64, 48, 5, 26, 59, 22.8]),
        ("_flwF~btbMg^_|B~WozDwQ_yF", .md, .center, [160, 100, 7, 55.3, 153, 46.8]),
        ("_flwF~btbMg^_|B~WozDwQ_yF", .md, .end, [160, 100, 7, 55.3, 153, 46.8]),
        ("_flwF~btbMg^_|B~WozDwQ_yF", .lg, .center, [320, 180, 10, 101, 310, 83.4]),
        ("_flwF~btbMg^_|B~WozDwQ_yF", .lg, .end, [320, 180, 10, 101, 310, 83.4]),
        ("_chxE_dtsYo}@o}@n}@o}@n}@n}@o}@n}@", .sm, .center, [64, 48, 16.6, 24, 16.6, 24]),
        ("_chxE_dtsYo}@o}@n}@o}@n}@n}@o}@n}@", .sm, .end, [41, 48, 5.1, 24, 5.1, 24]),
        ("_chxE_dtsYo}@o}@n}@o}@n}@n}@o}@n}@", .md, .center, [160, 100, 45, 50, 45, 50]),
        ("_chxE_dtsYo}@o}@n}@o}@n}@n}@o}@n}@", .md, .end, [84, 100, 7, 50, 7, 50]),
        ("_chxE_dtsYo}@o}@n}@o}@n}@n}@o}@n}@", .lg, .center, [320, 180, 95, 90, 95, 90]),
        ("_chxE_dtsYo}@o}@n}@o}@n}@n}@o}@n}@", .lg, .end, [151, 180, 10.5, 90, 10.5, 90]),
        ("_c`|@_c`|@?_|B", .sm, .center, [64, 48, 5, 24, 59, 24]),
        ("_c`|@_c`|@?_|B", .sm, .end, [64, 48, 5, 24, 59, 24]),
        ("_c`|@_c`|@?_|B", .md, .center, [160, 100, 7, 50, 153, 50]),
        ("_c`|@_c`|@?_|B", .md, .end, [160, 100, 7, 50, 153, 50]),
        ("_c`|@_c`|@?_|B", .lg, .center, [320, 180, 10, 90, 310, 90]),
        ("_c`|@_c`|@?_|B", .lg, .end, [320, 180, 10, 90, 310, 90]),
    ]

    @Test(arguments: boxes) func theBoxIsTheWebs(_ polyline: String, _ size: RouteLine.Size, _ align: RouteLine.Align, _ expected: [Double]) throws {
        let route = try #require(RouteFigureView.projection(polyline, size: size, align: align))
        let got = [route.width, route.height, route.start.x, route.start.y, route.end.x, route.end.y].map { ($0 * 1000).rounded() / 1000 }
        #expect(got == expected)
    }

    @Test(arguments: [nil, "", "??", "???"] as [String?]) func fewerThanTwoPointsDrawNothing(_ polyline: String?) {
        #expect(RouteFigureView.projection(polyline, size: .md, align: .center) == nil)
    }
}
