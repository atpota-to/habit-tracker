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

    /// Ends typing before a press reads the draft: a stepper keeps a typed
    /// number only as its focus goes, which a press on a button doesn't take.
    static func endTyping() async {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        try? await Task.sleep(for: .milliseconds(50))
    }

    /// Puts the caret after the words of the field that holds `text` once it
    /// has the keyboard, which SwiftUI gives it a moment later. Not through
    /// `TextField(selection:)`: a place set as the field takes the keyboard is
    /// lost, or lands after the first letter.
    ///
    /// With `touch`, a place in the window, the caret goes where the finger was:
    /// SwiftUI starts at the end, and UIKit moves it there only now and then.
    static func writeOn(after text: () -> String, touch: CGPoint? = nil) async {
        for _ in 0..<50 where !Task.isCancelled {
            if let field = now as? UITextView, field.text == text() {
                let place = touch.flatMap { field.closestPosition(to: field.convert($0, from: nil)) } ?? field.endOfDocument
                field.selectedTextRange = field.textRange(from: place, to: place)
                return
            }
            try? await Task.sleep(for: .milliseconds(20))
        }
    }
}

/// The touch that brings the keyboard to a field of several lines: its caret
/// goes to the finger, or for one beside or under the words, after them.
struct CaretByTouch: ViewModifier {
    let text: String
    let isFocused: Bool
    @State private var placing: Task<Void, Never>?

    func body(content: Content) -> some View {
        content
            // Once it has the keyboard, a touch is UIKit's to answer.
            .simultaneousGesture(
                SpatialTapGesture(coordinateSpace: .global).onEnded { place(at: $0.location) }, isEnabled: !isFocused)
            .onChange(of: isFocused) { _, isFocused in if !isFocused { placing?.cancel() } }
    }

    private func place(at touch: CGPoint) {
        placing?.cancel()
        placing = Task { await FirstResponder.writeOn(after: { text }, touch: touch) }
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
