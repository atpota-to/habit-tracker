// Return on a hardware keyboard: a page's one action, or the field's own while
// someone is typing (docs/ios/port/10-design-system.md §11; the web's
// `<form onSubmit>`).
//
// A button's key command goes ahead of whatever holds the keyboard. It would
// take a search's Return, which picks, and a text area's, which starts a line;
// and it overtakes the letters just before it when the app is busy, so a name
// typed fast loses its end. So while a field is typed in the button lets go of
// the key, and the field's `onSubmit` has it.

import SwiftUI

extension FocusedValues {
    @Entry fileprivate var takesReturn: Bool?
}

extension View {
    /// Return presses this button, but not from inside a field.
    func pressedByReturn() -> some View { modifier(PressedByReturn()) }

    /// A field: Return is its own while it is typed in.
    func takesReturn() -> some View { focusedValue(\.takesReturn, true) }
}

private struct PressedByReturn: ViewModifier {
    @FocusedValue(\.takesReturn) private var isTyping

    func body(content: Content) -> some View { content.keyboardShortcut(isTyping == true ? nil : .defaultAction) }
}
