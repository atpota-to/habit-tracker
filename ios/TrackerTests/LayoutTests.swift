// The page's columns, the board's grid and cards (docs/ios/port/
// 10-design-system.md §6.4, §9.2). The fades at a scrolling box's edges are
// ScrollEdgeTests'.

import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

@MainActor @Suite struct LayoutTests {
    // MARK: The page

    @Test func pageBody() {
        let phone = PageBodyLayout(isPhone: true, isWide: false).content(in: 402)
        #expect(phone.width == 402 - 2 * Space.gutter)
        #expect(phone.inset == Space.gutter)
        // 4% of the width, up to 48 a side, and up to 1120 of content.
        let pad = PageBodyLayout(isPhone: false, isWide: false)
        #expect(pad.content(in: 500).inset == 20)
        #expect(pad.content(in: 900).inset == 36)
        #expect(pad.content(in: 1210).inset == 48)
        let big = pad.content(in: 1376)
        #expect(big.width == 1120)
        #expect(big.inset == 128)
        #expect(PageBodyLayout(isPhone: false, isWide: true).content(in: 1376).width == 1280)
        // A page of settings, narrower than its room.
        let narrow = PageBodyLayout(isPhone: false, isWide: false, column: 680)
        #expect(narrow.content(in: 900).width == 680 && narrow.content(in: 900).inset == 110)
        #expect(narrow.content(in: 500).width == 460 && narrow.content(in: 500).inset == 20)
    }

    /// Side by side from 560 + the gap + 300, the main column taking nearly all
    /// of what is over.
    @Test func pageColumns() {
        let md = PageColumnsLayout(gap: 24, railMax: 340)
        #expect(md.columns(in: 884).isSplit)
        #expect(md.columns(in: 884).main == 560)
        #expect(md.columns(in: 884).rail == 300)
        #expect(!md.columns(in: 883).isSplit)
        #expect(md.columns(in: 883).main == 883)
        #expect(md.columns(in: 883).rail == 883, "under the main column, as wide as the page")
        let wide = md.columns(in: 1120)
        #expect(abs(wide.rail - 300.236) < 0.001)
        #expect(abs(wide.main + 24 + wide.rail - 1120) < 0.001)
        // A phone's rail, under the main column, is as wide as the page.
        #expect(PageColumnsLayout(gap: 24, railMax: nil).columns(in: 362).rail == 362)
    }

    @Test func aRailGoesUnder() throws {
        func page(_ mode: LayoutMode, hidden: Bool = false) -> some View {
            PageColumns {
                MainColumn { Color.red.frame(height: 100) }
                Rail(label: "Friends today", hideOnPhone: hidden) { Color.blue.frame(height: 160) }
            }
            .environment(\.layoutMode, mode)
        }
        #expect(try Measured(page(.desktop), in: CGSize(width: 1000, height: 900)).size.height == 160)
        #expect(try Measured(page(.desktop), in: CGSize(width: 700, height: 900)).size.height == 284)
        #expect(try Measured(page(.phone), in: CGSize(width: 362, height: 900)).size.height == 284)
        // Nothing is left of a rail the phone hides, its gap included.
        #expect(try Measured(page(.phone, hidden: true), in: CGSize(width: 362, height: 900)).size.height == 100)
    }

    // MARK: Board

    @Test func boardColumns() {
        let phone = BoardLayout(columns: .fitting(220), gap: 10)
        #expect(phone.count(in: 362) == 2, "never fewer than two")
        let pad = BoardLayout(columns: .fitting(220), gap: 14)
        #expect(pad.count(in: 453) == 2)
        #expect(pad.count(in: 687) == 2)
        #expect(pad.count(in: 688) == 3, "exactly three of 220 with two gaps")
        #expect(pad.count(in: 1120) == 4)
        #expect(BoardLayout(columns: .exactly(3), gap: 8).count(in: 100) == 3)
        #expect(BoardLayout(columns: .fitting(400, least: 1), gap: 10).count(in: 362) == 1)
        #expect(BoardLayout(columns: .fitting(400, least: 1), gap: 14).count(in: 900) == 2)
    }

    /// A phone's two columns would break words at the largest text sizes.
    @Test func boardWithLargeText() throws {
        let board = Board(label: "Tiles") {
            ForEach(0..<4) { _ in Color.red.frame(height: 40) }
        }
        func height(_ size: DynamicTypeSize, in width: CGFloat) throws -> CGFloat {
            try Measured(board.dynamicTypeSize(size), in: CGSize(width: width, height: 2000)).size.height
        }
        #expect(try height(.xxxLarge, in: 362) == 90)
        #expect(try height(.accessibility1, in: 362) == 190)
        #expect(try height(.accessibility5, in: 362) == 190)
        #expect(try height(.accessibility1, in: 900) == 90, "an iPad has room for two")
    }

    @Test func boardRows() {
        func slots(_ spans: [Int], _ columns: Int) -> [[Int]] {
            BoardLayout.slots(spans: spans, columns: columns).map { [$0.row, $0.column, $0.span] }
        }
        #expect(slots([1, 1, 1], 2) == [[0, 0, 1], [0, 1, 1], [1, 0, 1]])
        // A tile of two that doesn't fit leaves its row short, as a CSS grid
        // does.
        #expect(slots([1, 2, 1, 1], 2) == [[0, 0, 1], [1, 0, 2], [2, 0, 1], [2, 1, 1]])
        #expect(slots([1, 2, 1], 4) == [[0, 0, 1], [0, 1, 2], [0, 3, 1]])
        #expect(slots([5, 0], 3) == [[0, 0, 3], [1, 0, 1]])
        #expect(slots([], 2) == [])
    }

    /// Each tile is as tall as its row.
    @Test func boardTiles() throws {
        let board = Board(label: "Tiles") {
            Color.red.frame(minHeight: 40, maxHeight: .infinity)
            Color.green.frame(minHeight: 90, maxHeight: .infinity)
            Color.blue.frame(minHeight: 30, maxHeight: .infinity).boardSpan(2)
        }
        let painted = try Painted(board.frame(width: 210).fixedSize(horizontal: false, vertical: true), scale: 2)
        #expect(painted.height == 130 * 2)
        #expect(painted.colour(50, 85).a == 1, "the first is stretched to its row")
        #expect(painted.colour(105, 50).a == 0, "a gap of 10")
        #expect(painted.colour(105, 115).a == 1, "the last covers both")
    }

    // MARK: Inspector

    /// Its title has the panel's whole width at the largest text sizes: a
    /// second line of it would make the head taller.
    @Test func theInspectorsTitleHasRoom() throws {
        func panel(_ title: String) -> some View {
            InspectorPanel(
                title: title, actions: { Button("Edit") {}.buttonStyle(.concept(.secondary, size: .sm)) }, onClose: {}
            ) { Color.clear.frame(height: 10) }
            .fixedSize(horizontal: false, vertical: true)
            .dynamicTypeSize(.accessibility5)
        }
        let size = CGSize(width: Size.inspectorW, height: 2000)
        #expect(try Measured(panel("Meditate"), in: size).size.height == Measured(panel("Run"), in: size).size.height)
    }

    // MARK: Card

    @Test func cardPadding() throws {
        func height(_ pad: CardPadding, title: String? = nil) throws -> CGFloat {
            try Measured(
                ConceptCard(title: title, pad: pad) { Color.red.frame(height: 100) }, in: CGSize(width: 300, height: 900)
            ).size.height
        }
        #expect(try height(.md) == 140)
        #expect(try height(.lg) == 138)
        #expect(try height(.list) == 128)
        // A head of 44, pulled up 10 with 4 under it.
        #expect(try height(.md, title: "This week") == 178)
    }

    @Test func cardColours() throws {
        func card(_ tone: CardTone) throws -> Painted {
            try Painted(ConceptCard(tone: tone) { Color.clear.frame(width: 60, height: 20) }.environment(\.colorScheme, .light))
        }
        let surface = try card(.surface)
        let middle = Double(surface.height) / 8
        #expect(isNear(surface.colour(0.5, middle), NeutralTokens.fill2.light, within: 1.5), "a line of 1")
        #expect(isNear(surface.colour(1.5, middle), NeutralTokens.surface.light, within: 1))
        #expect(isNear(try card(.sunken).colour(0.5, middle), NeutralTokens.sunken.light, within: 1))
        #expect(isNear(try card(.tint(.moss)).colour(0.5, middle), LabelTokens.colors(.moss).tint.light, within: 1))
    }

    @Test func sectionHead() throws {
        let section = SectionBlock(title: "Friends today") { Color.red.frame(height: 50) }
        #expect(try Measured(section, in: CGSize(width: 300, height: 900)).size.height == 96)
        // Its action hangs over the edge by 4 and changes nothing's height.
        let action = SectionBlock(title: "Friends today", action: SectionAction(label: "See all", target: .perform {})) {
            Color.red.frame(height: 50)
        }
        #expect(try Measured(action, in: CGSize(width: 300, height: 900)).size == CGSize(width: 300, height: 96))
    }

    // MARK: The main column's place

    @Test func theLeavingPageNeverClearsTheNewOne() throws {
        let place = MainColumnFrame()
        let size = CGSize(width: 300, height: 100)
        _ = try Painted.inWindow(MainColumn { Color.red }.environment(\.mainColumnFrame, place), size: size)
        #expect(place.frame?.width == 300)
    }
}
