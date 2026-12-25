import SwiftUI
import Testing
import TrackerKit
import UIKit
@testable import Tracker

@MainActor @Suite(.serialized) struct TwoWindowsProbe {
    private func stack(_ from: UIViewController?) -> [Int] {
        guard let from else { return [] }
        return ((from as? UINavigationController).map { [$0.viewControllers.count] } ?? []) + from.children.flatMap(stack)
    }

    @Test func two() async throws {
        let app = UIApplication.shared
        func scenes() -> [UIWindowScene] { app.connectedScenes.compactMap { $0 as? UIWindowScene } }
        print("PROBE supports \(app.supportsMultipleScenes) scenes \(scenes().count)")
        app.requestSceneSessionActivation(nil, userActivity: nil, options: nil) { print("PROBE error \($0)") }
        for _ in 0..<200 where scenes().count < 2 { try await Task.sleep(for: .milliseconds(50)) }
        try await Task.sleep(for: .seconds(2))
        print("PROBE after scenes \(scenes().count) phase \(String(describing: AppContainer.shared.router.phase))")
        let router = AppContainer.shared.router
        router.openCreateAccount()
        try await Task.sleep(for: .seconds(3))
        for scene in scenes() {
            for window in scene.windows {
                print("PROBE window \(type(of: window)) \(window.bounds.size) pages \(stack(window.rootViewController))")
            }
        }
        router.visitorPath = []
    }
}
