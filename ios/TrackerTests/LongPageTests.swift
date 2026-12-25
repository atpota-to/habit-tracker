// Pages longer than a few screens (docs/ios/port/10-design-system.md §9.2): a
// list and a board with more on them than `LongPage.over` make only what is
// near the screen, and stand where they would whole.

import SwiftUI
import Testing
import TrackerKit
import UIKit
@testable import Tracker

@MainActor @Suite struct LongPageTests {
    private struct Item: Identifiable, Equatable {
        let id: Int
    }

    /// What was drawn, and where.
    @MainActor private final class Seen {
        var frames: [Int: CGRect] = [:]
    }

    private static let page = CGSize(width: 393, height: 700)

    /// A page in a window, laid out.
    private func open(_ content: some View, width: CGFloat = page.width, _ body: () throws -> Void) throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: ScrollView { content }.coordinateSpace(.named("page")).dynamicTypeSize(.large))
        host.safeAreaRegions = []
        window.rootViewController = host
        window.frame = CGRect(origin: .zero, size: CGSize(width: width, height: Self.page.height))
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: .now + 0.3)
        try body()
    }

    private func block(_ n: Int, height: CGFloat = 60, _ seen: Seen) -> some View {
        Color.clear.frame(maxWidth: .infinity, minHeight: height, maxHeight: .infinity)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("page")) } action: { seen.frames[n] = $0 }
    }

    /// Every fifth tile takes two columns, and some are taller than others.
    private func span(_ n: Int) -> Int { n % 5 == 2 ? 2 : 1 }
    private func tile(_ n: Int, _ seen: Seen) -> some View { block(n, height: n % 3 == 0 ? 90 : 70, seen).boardSpan(span(n)) }

    // MARK: A board

    @Test func theRowsOfABoard() {
        func rows(_ spans: [Int], _ columns: Int) -> [[Int]] {
            LongBoardRow.rows(spans.indices.map(Item.init), spans: spans, columns: columns).map { $0.items.map(\.id) }
        }
        #expect(rows([], 2).isEmpty)
        #expect(rows([1, 1, 1], 2) == [[0, 1], [2]])
        // One too wide for what is left starts the next row.
        #expect(rows([1, 2, 1, 1], 2) == [[0], [1], [2, 3]])
        #expect(rows([1, 2, 1, 1], 3) == [[0, 1], [2, 3]])
        #expect(rows([2, 2, 2], 1) == [[0], [1], [2]])
        #expect(LongBoardRow.rows([Item(id: 7), Item(id: 8)], spans: [1, 1], columns: 2).map(\.id) == [7])
    }

    /// The tiles near the screen are where a board kept whole has them, on a
    /// phone and at an iPad's width, and the rest aren't made.
    @Test(arguments: [(LayoutMode.phone, 393.0), (.desktop, 1000.0)])
    func aLongBoard(_ layout: LayoutMode, _ width: Double) throws {
        let whole = Seen(), long = Seen(), items = (0..<300).map(Item.init)
        try open(Board(label: "Whole") { ForEach(items) { tile($0.id, whole) } }.environment(\.layoutMode, layout), width: width) {
            #expect(whole.frames.count == 300)
        }
        try open(
            LongBoard(label: "Long", items: items) { span($0.id) } tile: { tile($0.id, long) }.environment(\.layoutMode, layout),
            width: width
        ) {
            #expect(!long.frames.isEmpty && long.frames.count < 80, "\(long.frames.count) tiles made")
            for (n, frame) in long.frames where frame.minY < Self.page.height {
                #expect(frame == whole.frames[n], "tile \(n)")
            }
            #expect(Set(whole.frames.filter { $0.value.minY < Self.page.height }.keys).isSubset(of: long.frames.keys))
        }
    }

    /// Many short boards, one under another: those near the screen alone.
    @Test func manyShortBoards() throws {
        func page(_ isLong: Bool) throws -> [Int: CGRect] {
            let seen = Seen(), boards = (0..<60).map(Item.init)
            try open(PageStack(isLong: isLong, spacing: 24) {
                ForEach(boards) { board in
                    let items = (0..<5).map { Item(id: board.id * 5 + $0) }
                    VStack(alignment: .leading, spacing: 10) {
                        Color.clear.frame(height: 20)
                        if isLong {
                            LongBoard(label: "Board", items: items) { span($0.id) } tile: { tile($0.id, seen) }
                        } else {
                            Board(label: "Board") { ForEach(items) { tile($0.id, seen) } }
                        }
                    }
                }
            }) {}
            return seen.frames
        }
        let whole = try page(false), long = try page(true)
        #expect(whole.count == 300)
        #expect(long.count < 80, "\(long.count) tiles made")
        for (n, frame) in whole where frame.minY < Self.page.height { #expect(long[n] == frame, "tile \(n)") }
    }

    // MARK: A list

    @Test func aLongList() throws {
        func made(_ count: Int) throws -> [Int: CGRect] {
            let seen = Seen()
            try open(ConceptList { ForEach((0..<count).map(Item.init)) { block($0.id, seen) } }) {}
            return seen.frames
        }
        let short = try made(LongPage.over), long = try made(300)
        #expect(short.count == LongPage.over, "a short one is whole")
        #expect(long.count < 60, "\(long.count) rows made")
        for (n, frame) in short where frame.maxY < Self.page.height { #expect(long[n] == frame, "row \(n)") }
    }
}
