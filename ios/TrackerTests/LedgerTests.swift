// The week's table as drawn (docs/ios/port/10-design-system.md §9.9): its
// columns, its rows' height and its cells. What VoiceOver reads is
// PrimitivesTests'.

import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

@MainActor @Suite struct LedgerTests {
    private static let days = (12...18).map { Ledger.Day(short: "Day \($0)", long: "Day \($0)", isToday: $0 == 18) }

    private func ledger(_ rows: [Ledger.Row], title: String? = nil, minWidth: CGFloat = 620) -> Ledger {
        Ledger(caption: "This week", days: Self.days, groups: [.init(id: "all", title: title, rows: rows)], minWidth: minWidth)
    }

    private func row(_ cells: [Ledger.Cell], _ color: TrackerLabel = .slate) -> Ledger.Row {
        .init(id: color.rawValue, name: "Water", color: color, target: .perform {}, cells: cells, summary: "4 days at 8")
    }

    /// Heads of 20, then rows 44 apart; a group's title is 32.
    @Test func heights() throws {
        func height(_ ledger: Ledger) throws -> CGFloat {
            try Measured(ledger.fixedSize(horizontal: false, vertical: true), in: CGSize(width: 700, height: 900)).size.height
        }
        #expect(try height(ledger([row([])])) == 64)
        #expect(try height(ledger([row([]), row([], .moss)])) == 108)
        #expect(try height(ledger([row([])], title: "Evening check-in")) == 96)
    }

    @Test func widthsGrowWithTheWords() {
        let widths = LedgerWidths(least: 620, name: 132, summary: 118)
        #expect(widths.pitch == 44)
        let large = widths.scaled(by: 2)
        #expect(large.least == 1240)
        #expect(large.name == 264)
        #expect(large.cell == 64)
        #expect(large.pitch == 76)
    }

    /// The days share what the name and the week's column leave, and each cell
    /// is drawn for what it holds.
    @Test func cells() throws {
        // 620 is 608 inside the outer gaps, which reach 6 past either side.
        let table = ledger([row([.value("8"), .done(), .note(), .nothing(), .pending(), .partial("5"), .future()])])
        let painted = try Painted.inWindow(
            table.frame(width: 608, height: 64).environment(\.colorScheme, .light), size: CGSize(width: 608, height: 64))
        let day = (608.0 - 132 - 118 - 8 * 6) / 7
        // Near a cell's leading edge, clear of what is in its middle.
        func at(_ i: Int, _ x: Double = 5, _ y: Double = 42) -> RGBA {
            painted.colour(132 + 6 + Double(i) * (day + 6) + x, y)
        }
        let tint = LabelTokens.colors(.slate).tint.light
        for i in 0..<3 { #expect(isNear(at(i), tint, within: 1.5)) }
        #expect(isNear(at(3, 0.5), NeutralTokens.rule.light, within: 3), "an outline")
        for i in 3..<7 { #expect(at(i).a == 0) }
        #expect((21..<64).allSatisfy { at(6, 1, Double($0)).a == 0 && at(6, 22, Double($0)).a == 0 }, "a day ahead is blank")
        // 32 high, in the middle of a row of 44.
        #expect(at(0, 20, 25).a == 0)
        #expect(isNear(at(0, 20, 27.5), tint, within: 1.5))
        #expect(isNear(at(0, 20, 56.5), tint, within: 1.5))
        #expect(at(0, 20, 59).a == 0)
    }

    /// Where it doesn't fit it keeps its width and scrolls; where there is more
    /// room its days grow.
    @Test func itScrollsOrGrows() throws {
        func content(in width: CGFloat) throws -> CGFloat {
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            let window = UIWindow(windowScene: scene)
            let host = UIHostingController(rootView: ledger([row([.value("8")])]).dynamicTypeSize(.large))
            host.safeAreaRegions = []
            window.rootViewController = host
            window.frame = CGRect(x: 0, y: 0, width: width, height: 200)
            window.isHidden = false
            defer { window.isHidden = true }
            host.view.layoutIfNeeded()
            func scroller(_ view: UIView) -> UIScrollView? {
                view as? UIScrollView ?? view.subviews.lazy.compactMap(scroller).first
            }
            return try #require(scroller(host.view)).contentSize.width
        }
        #expect(try content(in: 350) == 620)
        #expect(try content(in: 900) == 912)
    }
}
