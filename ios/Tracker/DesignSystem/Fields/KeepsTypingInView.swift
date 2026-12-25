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
    /// Takes the scroll view typing goes on in out of the keyboard's animation
    /// where that would cut it to nothing on the way, and the field with it.
    ///
    /// The system lays a sheet out twice for a keyboard (`SheetRoom`), and posts
    /// this between the two. In the first the keyboard covers the scroll view,
    /// which SwiftUI runs on to the sheet's foot; in the second it is itself
    /// again, but still short by all it had run on.
    fileprivate static func holdScrollStill() {
        guard MotionProbe.variant < 50 else { return }
        guard DeviceTraits.isPhone, var view = (now as? UIView)?.superview else { return }
        while !(view is UIScrollView) {
            guard let parent = view.superview else { return }
            view = parent
        }
        // It and the views SwiftUI clips it with.
        let size = view.bounds.size
        while view.bounds.size == size {
            // "bounds.size", and "bounds.size-2" where one was still going. They
            // add up, and one that starts short of where it goes is the one.
            let keys = view.layer.animationKeys() ?? [], sizes = keys.filter { $0.hasPrefix("bounds.size") }
            let start = sizes.reduce(0) { $0 + (((view.layer.animation(forKey: $1) as? CABasicAnimation)?.fromValue as? CGSize)?.height ?? 0) }
            MotionProbe.say("hold \(type(of: view)) \(view.bounds.height) start \(start) \(keys)")
            if start < 0 {
                for key in keys where key.hasPrefix("position") || key.hasPrefix("bounds.size") { view.layer.removeAnimation(forKey: key) }
            }
            guard let parent = view.superview else { return }
            view = parent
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
