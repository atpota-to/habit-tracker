// Who has the keyboard. UIKit has no question for it, so an action sent to no
// one in particular is answered by whoever would get the keys.

import UIKit

@MainActor enum FirstResponder {
    fileprivate static weak var found: UIResponder?

    /// The view typing goes to now, in the window in front.
    static var now: UIResponder? {
        found = nil
        UIApplication.shared.sendAction(#selector(UIResponder.reportFirstResponder), to: nil, from: nil, for: nil)
        return found
    }
}

private extension UIResponder {
    @objc func reportFirstResponder() { FirstResponder.found = self }
}
