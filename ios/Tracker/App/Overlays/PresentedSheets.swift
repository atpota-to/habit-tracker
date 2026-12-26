// What is over the page, as the system has it (docs/ios/port/
// 11-screens-home-checkin.md §2.1; I-79): when a page behind a sheet asks
// something, one sheet has to be down before the other goes up. A sheet put up
// while another is still on its way never comes, or leaves the first standing.

import UIKit

@MainActor enum PresentedSheets {
    /// Waits for everything over the page to have gone down.
    /// - Parameter window: the app's own, unless a test has one.
    static func areDown(in window: UIWindow? = nil) async { await wait { front(window) == nil } }

    /// Waits for the sheet just asked for to be up.
    static func isUp(in window: UIWindow? = nil) async {
        await wait { front(window).map { !$0.isBeingPresented && !$0.isBeingDismissed && $0.transitionCoordinator == nil } ?? false }
    }

    /// At most two seconds, whatever else is up. A sheet starts to move at the
    /// next update, so it looks after a moment, not at once.
    private static func wait(for isDone: () -> Bool) async {
        let clock = ContinuousClock(), end = clock.now + .seconds(2)
        repeat {
            guard (try? await Task.sleep(for: .milliseconds(30))) != nil else { return }
        } while !isDone() && clock.now < end
    }

    private static func front(_ window: UIWindow?) -> UIViewController? {
        (window ?? .inFront)?.rootViewController?.presentedViewController
    }
}

extension UIWindow {
    /// The app's own window, which its sheets are over.
    static var inFront: UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return (scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)?.keyWindow
    }

    /// What is over everything else in it, for what UIKit puts up.
    var frontmost: UIViewController? {
        var front = rootViewController
        while let next = front?.presentedViewController, !next.isBeingDismissed { front = next }
        return front
    }
}
