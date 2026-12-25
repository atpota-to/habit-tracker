// New tracker's columns on iPad (docs/ios/port/12-screens-trackers.md §11.2):
// where the web's own stylesheet puts them, read in a browser at each window.

import Foundation
import SwiftUI
import Testing
import TrackerKit
import UIKit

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

extension CreateColumnsTests {
    /// The iPad's foot over a red form, in a window of 600 by 500 whose last 20
    /// points are the system's.
    @MainActor @Suite struct Foot {
        /// - Parameter mark: Black, 40 high, the form as high again after it,
        ///   and scrolled into view.
        private func page(form height: CGFloat, mark: Bool = false) async throws -> Painted {
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            let window = UIWindow(windowScene: scene), size = CGSize(width: 600, height: 500)
            let host = UIHostingController(rootView: ScrollViewReader { scroll in
                StickyPage {
                    VStack(spacing: 0) {
                        Color(red: 1, green: 0, blue: 0).frame(height: height)
                        if mark {
                            Color.black.frame(height: 40).id("mark")
                            Color(red: 1, green: 0, blue: 0).frame(height: height)
                        }
                        Color(red: 0, green: 0, blue: 1).frame(height: 60).modifier(PadFoot())
                    }
                    .padding(.horizontal, 50)
                }
                .task {
                    guard mark, (try? await Task.sleep(for: .milliseconds(300))) != nil else { return }
                    scroll.scrollTo("mark")
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: 20) }
            .environment(\.colorScheme, .light))
            host.safeAreaRegions = []
            window.rootViewController = host
            window.frame = CGRect(origin: .zero, size: size)
            window.isHidden = false
            defer { window.isHidden = true }
            // The foot learns what is under it once it is laid out, and then fades in.
            try await Task.sleep(for: .milliseconds(600))
            return try .of(host.view, scale: 1)
        }

        @Test func itStaysAtTheWindowsFootWithTheFormFadingIntoIt() async throws {
            let page = try await page(form: 900)
            func green(_ x: Double, _ y: Double) -> Double { page.colour(x, y).g }
            // Its bar, over the last 20.
            #expect(page.colour(300, 450).b > 200 && page.colour(300, 450).r < 60)
            // The form is whole well over it, half gone just over it, and nowhere
            // under it or beside it.
            #expect(green(300, 380) < 40 && page.colour(300, 380).r > 200)
            #expect(green(300, 404) > 60 && green(300, 418) > green(300, 392) + 40)
            #expect(green(300, 490) > 200)
            #expect(green(46, 450) > 200)
        }

        /// What is scrolled into view stops 16 over it, as the web's does.
        @Test func whatIsScrolledToIsClearOfIt() async throws {
            let page = try await page(form: 600, mark: true)
            #expect(page.colour(300, 384).r < 60 && page.colour(300, 384).b < 60)
            #expect(page.colour(300, 350).r > 200, "its top is at 364")
            #expect(page.colour(300, 450).b > 200 && page.colour(300, 450).r < 60, "the foot")
        }

        /// The foot loses its line as a name is typed, which moves the page. The
        /// field keeps what was typed meanwhile.
        @Test func typingGoesOnAsItsHeightChanges() async throws {
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            let was = scene.keyWindow, window = UIWindow(windowScene: scene), typed = Typed()
            window.rootViewController = UIHostingController(rootView: NamePage(typed: typed))
            window.frame = CGRect(x: 0, y: 0, width: 600, height: 500)
            window.makeKeyAndVisible()
            defer {
                window.isHidden = true
                was?.makeKey()
            }
            func field(_ view: UIView) -> UITextField? { view as? UITextField ?? view.subviews.lazy.compactMap(field).first }
            for _ in 0..<100 where field(window) == nil { try await Task.sleep(for: .milliseconds(20)) }
            let name = try #require(field(window))
            name.becomeFirstResponder()
            try await Task.sleep(for: .milliseconds(300))
            for letter in "Winter miles" {
                name.insertText(String(letter))
                try await Task.sleep(for: .milliseconds(1))
            }
            try await Task.sleep(for: .milliseconds(300))
            #expect(typed.name == "Winter miles")
            #expect(name.text == "Winter miles")
        }

        @Observable final class Typed { var name = "" }

        /// Its field reads the name as it was when the page was last drawn.
        private struct NamePage: View {
            let typed: Typed

            var body: some View {
                let name = typed.name
                StickyPage {
                    VStack(spacing: 0) {
                        ConceptField(label: "Name", text: Binding { name } set: { typed.name = $0 }, error: name.isEmpty ? "Give it a name." : nil)
                        VStack(spacing: 0) {
                            if name.isEmpty { Text(verbatim: "Give it a name.") }
                            Color.blue.frame(height: 60)
                        }
                        .modifier(PadFoot())
                    }
                    .padding(.horizontal, 50)
                }
            }
        }

        @Test func itFollowsAShortForm() async throws {
            let page = try await page(form: 200)
            #expect(page.colour(300, 230).b > 200 && page.colour(300, 230).r < 60)
            #expect(page.colour(300, 196).r > 200 && page.colour(300, 196).g < 40, "nothing to fade")
        }
    }
}
