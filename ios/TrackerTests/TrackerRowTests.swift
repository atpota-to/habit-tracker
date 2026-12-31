// A tracker's row as drawn (docs/ios/port/10-design-system.md §9.9): its
// height, its action and its metric lines. Its presses and what VoiceOver reads
// are PrimitivesTests'.

import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

@MainActor @Suite struct TrackerRowTests {
    private func height(_ row: some View, in width: CGFloat = 362) throws -> CGFloat {
        try Measured(row.fixedSize(horizontal: false, vertical: true), in: CGSize(width: width, height: 900)).size.height
    }

    private func row(
        _ subtitle: String? = "5 of 8 glasses", action: TrackerRowAction? = .init(text: "Log", target: .perform {}),
        details: TrackerRowDetails? = nil
    ) -> TrackerRow {
        TrackerRow(
            color: .brick, icon: .run, name: "Run", subtitle: subtitle, target: .perform {}, action: action, details: details)
    }

    /// 58, and taller for a reading of two lines; never a third.
    @Test func heights() throws {
        #expect(try height(row()) == 58)
        #expect(try height(row(nil, action: nil)) == 58)
        let long = "14.1 of 20 km this week, and off your profile until you say so, on a line too long to be whole"
        // A name of 22, 1, and two lines of 18, in 7 above and below.
        #expect(try height(row(long), in: 230) == 73)
        #expect(try height(row(long + long + long), in: 230) == 73)
    }

    /// The lines start 8 under the row, 18 high and 1 apart, with 2 under them.
    @Test func metricLines() throws {
        func lines(_ n: Int, target: String? = nil, more: String? = nil) -> TrackerRowDetails {
            .init(lines: (0..<n).map { .init(id: "\($0)", label: "This month", text: "47.6 km", target: target) }, more: more)
        }
        #expect(try height(row(details: lines(0, more: "and 2 more"))) == 58, "no lines, no more of them")
        #expect(try height(row(details: lines(1))) == 86)
        #expect(try height(row(details: lines(3, more: "and 2 more"))) == 143)
        // A target too long for the line goes whole onto the next. (No reading
        // or action, whose own words would wrap in 200.)
        let target = row(nil, action: nil, details: lines(1, target: "at least 10 km"))
        #expect(try height(target) == 86)
        #expect(try height(target, in: 200) == 104)
    }

    @Test func actionSizes() throws {
        func width(_ action: TrackerRowAction) throws -> CGFloat {
            // The open target takes all the action leaves.
            let row = TrackerRow(color: .brick, icon: .run, name: "Run", action: action)
            let painted = try Painted(row.frame(width: 300).environment(\.colorScheme, .light))
            let ink = try #require(painted.ink)
            #expect(ink.maxX == 294)
            var x = 293.0
            while painted.colour(x, 29).a > 0 { x -= 0.25 }
            return 294 - x
        }
        #expect(abs(try width(.init(text: "Log", target: .perform {})) - 64) <= 0.5)
        #expect(abs(try width(.init(icon: .plus, target: .perform {})) - 64) <= 0.5)
        #expect(try width(.init(text: "Start", icon: .play, wide: true, target: .perform {})) >= 76)
    }

    @Test func actionColours() throws {
        /// The action's fill, clear of what is in it.
        func fill(_ kind: TrackerRowAction.Kind, pressed: Bool? = nil) throws -> Painted {
            let action = TrackerRowAction(label: "Done", icon: .check, kind: kind, pressed: pressed, target: .perform {})
            return try Painted(
                TrackerRow(color: .moss, icon: .stretch, name: "Stretch", action: action).frame(width: 300)
                    .environment(\.colorScheme, .light))
        }
        let colors = LabelTokens.colors(.moss)
        #expect(isNear(try fill(.tint).colour(240, 29), colors.tint.light, within: 1.5))
        #expect(isNear(try fill(.solid).colour(240, 29), colors.solid.light, within: 1.5))
        #expect(isNear(try fill(.toggle, pressed: true).colour(240, 29), colors.tint.light, within: 1.5))
        let open = try fill(.toggle, pressed: false)
        #expect(open.colour(240, 29).a == 0)
        #expect(isNear(open.colour(262, 8), NeutralTokens.lineField.light, within: 3), "a ring of 2")
        // The tracker's icon: 36, its tint, from 6 in (D-37).
        #expect(isNear(open.colour(9, 29), colors.tint.light, within: 1.5))
        #expect(open.colour(5, 29).a == 0)
        #expect(open.colour(43, 29).a == 0)
    }

    /// At the largest text sizes the action is under the words, which have the
    /// row's whole width.
    @Test func largestText() throws {
        let large = row().environment(\.dynamicTypeSize, .accessibility3)
        #expect(try height(large) > 58 + 44)
        #expect(try Measured(large, in: CGSize(width: 320, height: 900)).size.width == 320)
    }
}
