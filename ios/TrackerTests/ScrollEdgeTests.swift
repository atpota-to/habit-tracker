// The fades of 10 §6.5 over real scroll views in a window: what SwiftUI's
// scroll geometry says at rest, on the way, at the end and pulled past it
// (docs/ios/port/23-swiftui-xcode27.md §6.6's checks 1 to 3).

import SwiftUI
import Testing
import TrackerKit
import UIKit

@testable import Tracker

@MainActor @Suite struct ScrollEdgeTests {
    /// Black rows, so that anything lighter is a fade.
    private func rows(_ height: CGFloat) -> some View { Color.black.frame(width: 200, height: height) }

    /// 24 points at each edge that hides more, and nothing at one that doesn't.
    @Test func aBoxFadesWhereItHidesMore() async throws {
        let stage = try Stage(ScrollView { rows(600) }.scrollEdges())
        let scroll = try #require(stage.scrolls().first)
        try await stage.expect(top: false, bottom: true, "at rest")
        scroll.contentOffset.y = 200
        try await stage.expect(top: true, bottom: true, "on the way")
        scroll.contentOffset.y = 400
        try await stage.expect(top: true, bottom: false, "at its end")
        scroll.contentOffset.y = -40
        try await stage.expect(top: false, bottom: true, "pulled past its top", offset: 40)
    }

    @Test func aBoxThatFitsHasNoFade() async throws {
        let stage = try Stage(ScrollView { rows(200) }.scrollEdges())
        try await stage.expect(top: false, bottom: false, "at rest")
        try #require(stage.scrolls().first).contentOffset.y = -30
        try await stage.expect(top: false, bottom: false, "pulled", offset: 30)
    }

    /// The insets a screen gives a scroll view are not hidden content.
    @Test func safeAreaInsetsAreNotContent() async throws {
        let stage = try Stage(
            ScrollView { rows(600) }.safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: 30) }.scrollEdges())
        let scroll = try #require(stage.scrolls().first)
        #expect(scroll.contentOffset.y == -30, "UIKit's origin")
        try await stage.settle()
        #expect(stage.alpha(at: 40) == 1)
        #expect(stage.alpha(at: 199) < 0.2)
        scroll.contentOffset.y = 400
        try await stage.settle()
        #expect(stage.alpha(at: 1) < 0.2)
        #expect(stage.alpha(at: 199) == 1)
    }

    /// The bar's own colour rises 32 points over the page while more runs on
    /// under it.
    @Test func aFootFadesWhileThePageRunsUnder() async throws {
        let stage = try Stage(
            ScrollView { rows(400) }.scrollFoot(background: .white) { Color.clear.frame(height: 60) })
        let scroll = try #require(stage.scrolls().first)
        // The bar's top is at 140; the fade's room is 108 to 140.
        try await stage.settle()
        #expect(stage.red(at: 100) < 5)
        #expect(stage.red(at: 138) > 200)
        #expect(stage.red(at: 124) > 60 && stage.red(at: 124) < 200)
        scroll.contentOffset.y = 260
        try await stage.settle()
        #expect(stage.red(at: 138) < 5, "the page has ended")
    }

    /// On a whole screen, under a navigation bar and over the home indicator:
    /// the fade is there for eight points too many and not for a page that just
    /// fits.
    @Test(arguments: [CGFloat(0), 8]) func aFootOnAWholeScreen(_ extra: CGFloat) async throws {
        let screen = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            .effectiveGeometry.coordinateSpace.bounds.size
        func page(_ height: CGFloat) -> some View {
            NavigationStack {
                ScrollView { Color.black.frame(height: height) }
                    .scrollFoot(background: .white) { Color.clear.frame(height: 60) }
                    .navigationTitle(Text(verbatim: "Page"))
                    .navigationBarTitleDisplayMode(.inline)
            }
        }
        let trial = try Stage(page(100), size: screen, safeArea: true)
        try await trial.settle()
        let insets = try #require(trial.scrolls().first).adjustedContentInset
        #expect(insets.top > 60 && insets.bottom > 60, "\(insets)")

        let stage = try Stage(page(screen.height - insets.top - insets.bottom + extra), size: screen, safeArea: true)
        try await stage.settle()
        let barTop = screen.height - insets.bottom
        #expect((stage.red(at: barTop - 4) > 150) == (extra > 0))
        #expect(stage.red(at: barTop - 60) < 5)
        #expect(stage.red(at: barTop + 4) > 250)
    }

    @Test func thePagesEmptyEndIsNotContent() async throws {
        let stage = try Stage(
            ScrollView { rows(150).padding(.bottom, 24) }
                .scrollFoot(background: .white, endPadding: 24) { Color.clear.frame(height: 40) })
        try await stage.settle()
        #expect(stage.red(at: 148) < 5)
    }

    /// A row that scrolls sideways inside a page with a foot: each reads its
    /// own.
    @Test func aRowInsideAPage() async throws {
        let stage = try Stage(
            ScrollView {
                VStack(spacing: 0) {
                    // Clear of the system's own effect under the status bar.
                    rows(70)
                    ScrollView(.horizontal) { Color.black.frame(width: 500, height: 40) }.scrollEdges(.horizontal)
                    rows(400)
                }
            }
            .scrollFoot(background: .white) { Color.clear.frame(height: 40) })
        let row = try #require(stage.scrolls().first { $0.contentSize.width > 200 })
        try await stage.settle()
        #expect(stage.red(at: 158) > 200, "the page's foot")
        #expect(stage.alpha(at: 90, x: 1) == 1)
        #expect(stage.alpha(at: 90, x: 199) < 0.2)
        row.contentOffset.x = 300
        try await stage.settle()
        #expect(stage.alpha(at: 90, x: 1) < 0.2)
        #expect(stage.alpha(at: 90, x: 199) == 1)
        #expect(stage.red(at: 158) > 200)
    }

    /// First run's panel on iPad, as tall as its step and the foot: on a step
    /// taller than the one before, nothing is under the foot once it is there,
    /// and in a window with less room than that, something is.
    @Test(arguments: [false, true]) func aPanelGrowsWithItsPage(_ animated: Bool) async throws {
        let steps = Steps()
        let stage = try Stage(Panel(steps: steps), size: CGSize(width: 200, height: 300))
        try await stage.settle { stage.alpha(at: 70) < 0.1 && stage.alpha(at: 100) > 0.9 }
        #expect(stage.red(at: 38) < 5)
        #expect(stage.alpha(at: 70) < 0.1, "the step's empty end; its foot is at 72 to 112")
        #expect(stage.red(at: 100) > 250 && stage.alpha(at: 100) > 0.9)
        #expect(stage.alpha(at: 116) < 0.1, "the panel has ended")
        withAnimation(animated ? .linear(duration: 0.1) : nil) { steps.isLast = true }
        try await stage.settle { stage.red(at: 98) < 5 && stage.alpha(at: 130) < 0.1 && stage.alpha(at: 170) > 0.9 }
        #expect(stage.red(at: 98) < 5)
        #expect(stage.alpha(at: 130) < 0.1, "its foot is at 132 to 176")
        #expect(stage.red(at: 170) > 250 && stage.alpha(at: 170) > 0.9)
        #expect(stage.alpha(at: 180) < 0.1)

        let small = try Stage(Panel(steps: steps), size: CGSize(width: 200, height: 120))
        try await small.settle { small.red(at: 74) > 200 }
        #expect(small.red(at: 74) > 200, "the foot is at 76, and the step runs on under it")
        #expect(small.red(at: 40) < 5)
    }

    /// A `List` is a scroll view the system builds: the same origin.
    @Test func aListReadsTheSame() async throws {
        let stage = try Stage(
            List(0..<30, id: \.self) { _ in Color.black.listRowInsets(EdgeInsets()).listRowBackground(Color.black) }
                .listStyle(.plain).environment(\.defaultMinListRowHeight, 30).scrollEdges())
        try await stage.settle()
        #expect(stage.alpha(at: 1) > 0.9)
        #expect(stage.alpha(at: 199) < 0.2)
        // Its length is a guess until its rows are drawn, so its end moves.
        let scroll = try #require(stage.scrolls().first)
        for _ in 0..<5 {
            scroll.contentOffset.y = scroll.contentSize.height - scroll.bounds.height
            try await stage.settle()
        }
        #expect(stage.alpha(at: 1) < 0.2)
        #expect(stage.alpha(at: 199) > 0.9)
    }

    /// With a hardware keyboard connected nothing dims a focused control.
    @Test func aKeyboardLiftsTheFades() async throws {
        let stage = try Stage(ScrollView { rows(600) }.scrollEdges().environment(\.hardwareKeyboard, true))
        try await stage.expect(top: false, bottom: false, "with a keyboard")
        let foot = try Stage(
            ScrollView { rows(400) }.scrollFoot(background: .white) { Color.clear.frame(height: 60) }
                .environment(\.hardwareKeyboard, true))
        try await foot.settle()
        #expect(foot.red(at: 138) < 5)
    }
}

@Observable @MainActor private final class Steps { var isLast = false }

/// Two steps of a flow, over a foot.
private struct Panel: View {
    let steps: Steps

    var body: some View {
        NoTallerThanItsPage(isOn: true) {
            ScrollView {
                VStack(spacing: 0) {
                    Color.black.frame(width: 200, height: steps.isLast ? 100 : 40).id(steps.isLast)
                        .transition(.offset(x: 12).combined(with: .opacity))
                }
                .padding(.bottom, 32)
            }
            .scrollFoot(background: .white, endPadding: 32, hint: steps.isLast) {
                Color.clear.frame(height: steps.isLast ? 44 : 40)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// A view on show in a window of its own, 200 by 200 at the screen's corner. The
/// system's own effect under the status bar reaches the top 60 of a page.
@MainActor private final class Stage {
    private let window: UIWindow
    private let host: UIViewController
    private var painted: Painted?

    init(_ view: some View, size: CGSize = CGSize(width: 200, height: 200), safeArea: Bool = false) throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: view.dynamicTypeSize(.large))
        if !safeArea { host.safeAreaRegions = [] }
        host.view.backgroundColor = .clear
        self.host = host
        window.backgroundColor = .clear
        window.rootViewController = host
        window.frame = CGRect(origin: .zero, size: size)
        window.isHidden = false
        host.view.layoutIfNeeded()
    }

    isolated deinit { window.isHidden = true }

    func scrolls() -> [UIScrollView] {
        func all(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(all) }
        return all(host.view).compactMap { $0 as? UIScrollView }
    }

    /// Past the fade's 0.12 seconds, then a picture. On a busy machine the page
    /// may not have been laid out by then: `isRight` gives it ten seconds more.
    func settle(_ isRight: () -> Bool = { true }) async throws {
        try await Task.sleep(for: .seconds(0.4))
        painted = try Painted.of(host.view)
        for _ in 0..<100 where !isRight() {
            try await Task.sleep(for: .milliseconds(100))
            painted = try Painted.of(host.view)
        }
    }

    func alpha(at y: Double, x: Double = 100) -> Double { painted?.colour(x, y).a ?? -1 }
    func red(at y: Double) -> Double { painted?.colour(100, y).r ?? -1 }

    func expect(top: Bool, bottom: Bool, _ when: String, offset: Double = 0) async throws {
        var isTop: Bool { alpha(at: offset + 1) < 0.2 }
        var isBottom: Bool { alpha(at: 199) < 0.2 }
        try await settle { isTop == top && isBottom == bottom }
        #expect(isTop == top, "\(when): the top")
        #expect(isBottom == bottom, "\(when): the bottom")
    }
}
