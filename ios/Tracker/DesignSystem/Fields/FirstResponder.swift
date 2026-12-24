// Who has the keyboard. UIKit has no question for it, so an action sent to no
// one in particular is answered by whoever would get the keys.

import SwiftUI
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

extension View {
    /// What a touch beside or under a field's words does. It is behind the
    /// field: a tap on what holds the field answers a touch in the words too,
    /// and now and then takes the caret from where the finger put it.
    func onTapBehind(isEnabled: Bool = true, _ action: @escaping () -> Void) -> some View {
        background {
            Color.clear.contentShape(.rect).onTapGesture(perform: action).allowsHitTesting(isEnabled).accessibilityHidden(true)
        }
    }
}

private extension UIResponder {
    @objc func reportFirstResponder() { FirstResponder.found = self }
}
