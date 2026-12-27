// How tall the system is told a phone's sheet may be (docs/ios/port/
// 10-design-system.md §9.7): as tall as what is in it, and the full height
// only for one with more in it than it shows.

import SwiftUI
import Testing
import UIKit
@testable import Tracker

@MainActor @Suite(.serialized) struct SheetDetentsTests {
    /// The heights offered while a sheet of so many rows comes up and stands
    /// still, each once as it changes, until `isDone` with the last.
    private func offered(rows: Int, until isDone: ([UISheetPresentationController.Detent.Identifier]) -> Bool) async throws
        -> [[UISheetPresentationController.Detent.Identifier]] {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let was = scene.keyWindow, window = UIWindow(windowScene: scene)
        let page = UIHostingController(rootView: Color.clear.sheet(isPresented: .constant(true)) {
            SheetScaffold(title: "Pause check-ins") {
                ForEach(0..<rows, id: \.self) { Text(verbatim: "Row \($0)").frame(height: 60) }
            } footer: {
                Button("Cancel") {}.buttonStyle(.concept(.secondary))
            }
        })
        window.rootViewController = page
        window.makeKeyAndVisible()
        defer {
            page.dismiss(animated: false)
            window.isHidden = true
            was?.makeKey()
        }
        var seen: [[UISheetPresentationController.Detent.Identifier]] = [], ticks = 0
        // A second and a half standing still, or five for `isDone`.
        while ticks < 150 || (ticks < 500 && !isDone(seen.last ?? [])) {
            try await Task.sleep(for: .milliseconds(10))
            guard let up = page.presentedViewController, let sheet = up.sheetPresentationController else { continue }
            let now = sheet.detents.map(\.identifier)
            if now != seen.last { seen.append(now) }
            if !up.isBeingPresented { ticks += 1 }
        }
        return seen
    }

    /// It comes up at half the screen, where more of it scrolls, before it has
    /// its own height: that isn't more than it shows.
    @Test(.enabled(if: UIDevice.current.userInterfaceIdiom == .phone), arguments: [3, 6])
    func oneThatFitsHasOneHeight(rows: Int) async throws {
        let seen = try await offered(rows: rows) { _ in true }
        #expect(!seen.isEmpty && seen.allSatisfy { !$0.contains(.large) }, "\(seen)")
    }

    @Test(.enabled(if: UIDevice.current.userInterfaceIdiom == .phone)) func oneWithMoreCanBePulledUp() async throws {
        let seen = try await offered(rows: 20) { $0.contains(.large) }
        #expect(seen.last?.contains(.large) == true, "\(seen)")
    }

    /// In an iPad's small window a keyboard moves the sheet by how tall it is.
    /// One whose height went by where it stands was laid out for ever, and the
    /// app with it, once Files' keyboard went.
    @Test func itsHeightIsNotByWhereItStands() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let was = scene.keyWindow, window = UIWindow(windowScene: scene)
        let page = UIHostingController(rootView: Color.clear.sheet(isPresented: .constant(true)) {
            SheetScaffold(title: "Your data") { Text(verbatim: "Row") } footer: { Button("Cancel") {} }.environment(\.layoutMode, .phone)
        })
        window.rootViewController = page
        window.makeKeyAndVisible()
        defer {
            page.dismiss(animated: false)
            window.isHidden = true
            was?.makeKey()
        }
        for _ in 0..<500 where page.presentedViewController?.isBeingPresented != false { try await Task.sleep(for: .milliseconds(10)) }
        let up = try #require(page.presentedViewController), sheet = try #require(up.sheetPresentationController)
        try await Task.sleep(for: .milliseconds(300))
        let rest = up.view.safeAreaInsets.bottom, offered = sheet.detents.map(\.identifier)
        for inset in [0, 4, 9.5, 15.5, 28, 60] as [CGFloat] {
            up.additionalSafeAreaInsets.bottom = inset - rest
            try await Task.sleep(for: .milliseconds(150))
            // To the pixel: a screen of three to a point has no half of one.
            #expect(abs(up.view.safeAreaInsets.bottom - inset) < 0.5)
            // The first is enough: at 15.5 it would never come back.
            try #require(sheet.detents.map(\.identifier) == offered, "\(inset) at its foot")
        }
    }
}
