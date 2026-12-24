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

    /// Puts the caret after the words of the field that holds `text` once it
    /// has the keyboard, which SwiftUI gives it a moment later. Not through
    /// `TextField(selection:)`: a place set as the field takes the keyboard is
    /// lost, or lands after the first letter.
    static func writeOn(after text: () -> String) async {
        for _ in 0..<50 where !Task.isCancelled {
            if let field = now as? UITextView, field.text == text() {
                field.selectedRange = NSRange(location: field.text.utf16.count, length: 0)
                return
            }
            try? await Task.sleep(for: .milliseconds(20))
        }
    }
}

private extension UIResponder {
    @objc func reportFirstResponder() { FirstResponder.found = self }
}
