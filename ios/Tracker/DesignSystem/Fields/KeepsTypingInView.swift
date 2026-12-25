// What is being typed stays in view in a sheet (docs/ios/port/
// 10-design-system.md §9.7).

import SwiftUI

extension View {
    /// On a sheet's scroll view. The keyboard makes the sheet shorter instead
    /// of covering it, so the scroll view never learns that the field being
    /// typed in went under the foot.
    func keepsTypingInView() -> some View { modifier(KeepsTypingInView()) }
}

private struct KeepsTypingInView: ViewModifier {
    private struct Moment: Hashable {
        var height: CGFloat = 0
        var keys = 0
    }

    @State private var moment = Moment()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: CGFloat.self) { $0.visibleRect.height } action: { moment.height = $1 }
            .onReceive(Self.posted(UITextField.textDidBeginEditingNotification)) { _ in moment.keys += 1 }
            .onReceive(Self.posted(UITextView.textDidBeginEditingNotification)) { _ in moment.keys += 1 }
            .onReceive(Self.posted(UITextView.textDidChangeNotification)) { _ in moment.keys += 1 }
            .onReceive(Self.posted(UIResponder.keyboardWillShowNotification)) { _ in FirstResponder.holdScrollStill() }
            .task(id: moment) {
                // Once the sheet has its new height.
                guard (try? await Task.sleep(for: .milliseconds(60))) != nil else { return }
                FirstResponder.scrollIntoView(animated: !reduceMotion)
            }
    }

    private static func posted(_ name: Notification.Name) -> NotificationCenter.Publisher {
        NotificationCenter.default.publisher(for: name)
    }
}

extension FirstResponder {
    fileprivate static func holdScrollStill() {
        var parent = (now as? UIView)?.superview
        while let view = parent, !(view is UIScrollView) { parent = view.superview }
        let size = parent?.bounds.size
        while let view = parent, view.bounds.size == size {
            view.layer.removeAnimation(forKey: "bounds.size")
            view.layer.removeAnimation(forKey: "position")
            parent = view.superview
        }
    }

    /// Scrolls to the field typing goes to, as little as shows all of it; to
    /// its caret where it is taller than the room there is.
    fileprivate static func scrollIntoView(animated: Bool) {
        guard let field = now as? UIView & UITextInput else { return }
        // Clear of the field's own edge and of the fade beyond it.
        let room = Space.s3 + Size.fadeEdge
        let whole = field.bounds.insetBy(dx: 0, dy: -room)
        var parent = field.superview
        while let view = parent {
            if let scroll = view as? UIScrollView {
                var part = whole
                if whole.height > scroll.bounds.height, let caret = field.selectedTextRange?.end {
                    part = field.caretRect(for: caret).insetBy(dx: 0, dy: -room)
                }
                scroll.scrollRectToVisible(field.convert(part, to: scroll), animated: animated)
            }
            parent = view.superview
        }
    }
}
