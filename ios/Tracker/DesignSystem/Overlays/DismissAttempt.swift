// A sheet that won't be swiped away while it holds something unsaved, and asks
// instead (docs/ios/port/13-screens-social-you.md §15.1). SwiftUI holds the
// sheet (`.interactiveDismissDisabled`) and says nothing of the try; UIKit
// tells the presentation's delegate, which is SwiftUI's own. So a relay stands
// in front of that delegate, hears the try, and passes everything on.

import SwiftUI
import UIKit

extension View {
    /// Runs when someone tries to swipe away the sheet this is in, tap outside
    /// it or close it with the keyboard, while `.interactiveDismissDisabled()`
    /// holds it (`.holdsSheet()` round a `SheetScaffold`).
    func onDismissAttempt(perform action: @escaping () -> Void) -> some View {
        background { DismissAttempts(action: action).accessibilityHidden(true) }
    }
}

private struct DismissAttempts: UIViewControllerRepresentable {
    let action: () -> Void

    func makeUIViewController(context: Context) -> DismissWatcher { DismissWatcher() }

    func updateUIViewController(_ watcher: DismissWatcher, context: Context) {
        watcher.relay.action = action
        watcher.listen()
    }

    static func dismantleUIViewController(_ watcher: DismissWatcher, coordinator: ()) { watcher.leave() }
}

private final class DismissWatcher: UIViewController {
    let relay = DismissRelay()
    private weak var presentation: UIPresentationController?

    override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        listen()
    }

    /// Stands in front of the sheet's delegate, again if SwiftUI set its own
    /// since.
    func listen() {
        var root: UIViewController = self
        while let parent = root.parent { root = parent }
        // Asked of a controller nobody presented, UIKit would make one.
        guard root.presentingViewController != nil, let presentation = root.presentationController,
              presentation.delegate !== relay else { return }
        relay.next = presentation.delegate
        presentation.delegate = relay
        self.presentation = presentation
    }

    func leave() {
        if let presentation, presentation.delegate === relay { presentation.delegate = relay.next }
        presentation = nil
    }
}

private final class DismissRelay: NSObject, UISheetPresentationControllerDelegate {
    var action: () -> Void = {}
    /// SwiftUI's. UIKit asks the two below on the main thread, as it calls
    /// everything here; NSObject only doesn't say so.
    nonisolated(unsafe) weak var next: (any UIAdaptivePresentationControllerDelegate)?

    func presentationControllerDidAttemptToDismiss(_ presentation: UIPresentationController) {
        next?.presentationControllerDidAttemptToDismiss?(presentation)
        action()
    }

    nonisolated override func responds(to selector: Selector!) -> Bool {
        super.responds(to: selector) || next?.responds(to: selector) == true
    }

    nonisolated override func forwardingTarget(for selector: Selector!) -> Any? {
        next?.responds(to: selector) == true ? next : super.forwardingTarget(for: selector)
    }
}
