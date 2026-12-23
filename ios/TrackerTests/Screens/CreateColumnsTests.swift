// New tracker's columns on iPad (docs/ios/port/12-screens-trackers.md §11.2):
// where the web's own stylesheet puts them, read in a browser at each window.

import Foundation
import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

struct CreateColumnsTests {
    /// A window's width, then where each column starts and how wide it is.
    nonisolated private static let web: [[CGFloat]] = [
        [1000, 40, 189.33, 255.33, 369.34, 650.67, 309.33],
        [1024, 40.95, 195.91, 264.05, 375.91, 667.14, 315.91],
        [1032, 41.27, 198.09, 266.95, 378.09, 672.64, 318.09],
        [1100, 44, 216.66, 291.66, 396.67, 719.33, 336.67],
        [1133, 45.31, 220, 297.95, 408.55, 739.14, 348.55],
        [1180, 47.19, 220, 302.19, 435.63, 772.81, 360],
        [1194, 47.75, 220, 303.44, 447.13, 786.25, 360],
        [1210, 48, 220, 304.5, 461, 802, 360],
        [1280, 48, 220, 308, 520, 868, 360],
        [1366, 91, 220, 351, 520, 911, 360],
        [1376, 96, 220, 356, 520, 916, 360]
    ]

    @Test(arguments: web)
    func theWebsColumns(_ row: [CGFloat]) {
        let columns = CreateColumns().columns(in: row[0]), frames = [columns.steps, columns.form, columns.preview]
        let ours = frames.flatMap { [$0.minX, $0.width] }
        #expect(zip(ours, row.dropFirst()).allSatisfy { abs($0 - $1) < 0.1 }, "\(row[0]): \(ours)")
        #expect(!columns.wraps)
    }

    /// A window with no room for three, such as an iPad held upright: how it
    /// will look goes under the form.
    @Test(arguments: [700, 744, 820, 834] as [CGFloat])
    func thePreviewGoesUnder(_ window: CGFloat) {
        let columns = CreateColumns().columns(in: window), pad = Space.mainPad(width: window)
        #expect(columns.wraps && columns.preview.minX == columns.form.minX)
        #expect(abs(columns.steps.minX - pad) < 0.01 && columns.form.maxX <= window - pad + 0.01)
        #expect(columns.form.width >= 360 && columns.preview.width == min(columns.form.width, 360))
    }

    /// The largest text has one column, no wider than a line is read.
    @Test func oneColumnForTheLargestText() {
        let columns = CreateColumns(stacks: true).columns(in: 1180)
        #expect(columns.form.width == 680 && columns.steps == columns.form && columns.form.midX == 590 && columns.wraps)
        #expect(CreateColumns(stacks: true).columns(in: 700).form.width == 700 - 2 * Space.mainPad(width: 700))
    }
}
