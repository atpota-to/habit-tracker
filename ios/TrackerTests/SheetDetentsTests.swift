// How tall the system is told a phone's sheet may be (docs/ios/port/
// 10-design-system.md §9.7): what is in it, and the full height only for one
// that holds more than the screen does.

import SwiftUI
import Testing
import UIKit
@testable import Tracker

@MainActor @Suite(.serialized) struct SheetDetentsTests {
    /// Each change of the heights offered, from the moment the sheet comes up
    /// until it has stood still, and whether the last ones have the full height.
    private func offered(_ content: some View) async throws -> [[UISheetPresentationController.Detent.Identifier]] {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let was = scene.keyWindow, window = UIWindow(windowScene: scene)
        let page = UIHostingController(rootView: Color.clear.sheet(isPresented: .constant(true)) {
            SheetScaffold(title: "Pause check-ins") { content } footer: { Button("Cancel") {}.buttonStyle(.concept(.secondary)) }
        })
        window.rootViewController = page
        window.makeKeyAndVisible()
        defer {
            page.dismiss(animated: false)
            window.isHidden = true
            was?.makeKey()
        }
        var seen: [[UISheetPresentationController.Detent.Identifier]] = []
        for _ in 0..<400 {
            try await Task.sleep(for: .milliseconds(5))
            guard let sheet = page.presentedViewController?.sheetPresentationController else { continue }
            let now = sheet.detents.map(\.identifier)
            if now != seen.last { seen.append(now) }
        }
        return seen
    }

    @Test(.enabled(if: UIDevice.current.userInterfaceIdiom == .phone), arguments: [3, 5, 7, 9]) func explore(rows: Int) async throws {
        let seen = try await offered(VStack(spacing: 8) { ForEach(0..<rows, id: \.self) { Text(verbatim: "Row \($0)").frame(height: 60) } })
        print("DETENTS \(rows)", seen.map { $0.map(\.rawValue) })
    }
}
