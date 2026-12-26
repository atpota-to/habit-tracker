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
            .onReceive(Self.posted(UIResponder.keyboardWillShowNotification)) { _ in FirstResponder.meetKeyboard(animated: !reduceMotion) }
            .onAppear { Trace.start() }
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
    /// Has the scroll view typing goes on in go with a keyboard that comes, and
    /// the field with it, over the foot that would cover it.
    ///
    /// The system lays a sheet out twice for one (`SheetRoom`), and posts this
    /// between the two, inside the keyboard's animation. In the first the
    /// scroll view runs on under the keyboard; in the second it ends over it,
    /// and what the first set going would start from as much too short as it
    /// was too tall: cut to nothing, where it is short. So it is sent now to
    /// where the second ends.
    fileprivate static func meetKeyboard(animated: Bool) {
        guard DeviceTraits.isPhone, let field = now as? UIView & UITextInput, let scroll = scrollView(around: field) else { return }
        let covered = scroll.adjustedContentInset.bottom, grown = scroll.layer.grown
        Trace.start()
        Trace.say("meet scroll \(scroll.bounds) content \(scroll.contentSize) covered \(covered) grown \(grown) inherited \(UIView.inheritedAnimationDuration)"); Trace.up(from: scroll)
        guard grown != 0 else { return }

        // It, the views SwiftUI clips it with, and the fade at its edges.
        var views: [UIView] = [scroll]
        while let next = views.last?.superview, next.bounds.size == scroll.bounds.size { views.append(next) }
        let fades = [views.last, views.last?.superview].flatMap { $0?.layer.mask?.sublayers ?? [] }
        for layer in views.map(\.layer) + fades { layer.scaleGrowth(by: (grown + covered) / grown) }

        // SwiftUI puts it back where it was in the second.
        let motion = scroll.layer.animation(forKey: "bounds.size") as? CABasicAnimation
        DispatchQueue.main.async {
            let height = scroll.bounds.height, part = scroll.convert(part(of: field, in: height), from: field)
            let was = scroll.contentOffset.y
            let y = max(0, min(max(was, part.maxY - height), part.minY, scroll.contentSize.height - height))
            Trace.say("async \(scroll.bounds) adj \(scroll.adjustedContentInset.bottom) offset \(was) -> \(y) part \(part)")
            scroll.contentOffset.y = y
            guard animated, y != was, let move = motion?.copy() as? CABasicAnimation else { return }
            move.keyPath = "bounds.origin"
            move.fromValue = CGPoint(x: 0, y: was - y)
            move.toValue = CGPoint.zero
            scroll.layer.add(move, forKey: "bounds.origin")
        }
    }

    private static func scrollView(around field: UIView) -> UIScrollView? {
        var view = field.superview
        while let one = view, !(one is UIScrollView) { view = one.superview }
        return view as? UIScrollView
    }

    /// What of a field has to show: all of it, clear of its own edge and of the
    /// fade beyond it; its caret where it is taller than the room there is.
    private static func part(of field: UIView & UITextInput, in height: CGFloat) -> CGRect {
        let room = Space.s3 + Size.fadeEdge, whole = field.bounds.insetBy(dx: 0, dy: -room)
        guard whole.height > height, let caret = field.selectedTextRange?.end else { return whole }
        return field.caretRect(for: caret).insetBy(dx: 0, dy: -room)
    }

    /// Scrolls to what has to show of the field typing goes to, no further.
    fileprivate static func scrollIntoView(animated: Bool) {
        guard let field = now as? UIView & UITextInput else { return }
        var parent = field.superview
        while let view = parent {
            if let scroll = view as? UIScrollView {
                let part = scroll.convert(part(of: field, in: scroll.bounds.height), from: field)
                // On its way there with the keyboard, UIKit would count what is
                // left to go twice.
                if !scroll.bounds.inset(by: scroll.adjustedContentInset).contains(part.intersection(CGRect(origin: .zero, size: scroll.contentSize))) {
                    Trace.say("60ms scroll \(scroll.contentOffset) adj \(scroll.adjustedContentInset) \(part)")
                    scroll.scrollRectToVisible(part, animated: animated)
                }
            }
            parent = view.superview
        }
    }
}

private extension CALayer {
    /// The sizes and places a layout has just set going, not on the screen yet.
    private var going: [(key: String, move: CABasicAnimation)] {
        (animationKeys() ?? []).filter { $0.hasPrefix("bounds.size") || $0.hasPrefix("position") }
            .compactMap { key in (animation(forKey: key) as? CABasicAnimation).map { (key, $0) } }
            .filter { $0.move.isAdditive && $0.move.beginTime == 0 }
    }

    /// How much taller than it is it starts.
    var grown: CGFloat { going.compactMap { ($0.move.fromValue as? CGSize)?.height }.reduce(0, +) }

    func scaleGrowth(by scale: CGFloat) {
        for (key, move) in going {
            guard let move = move.copy() as? CABasicAnimation else { continue }
            if let from = move.fromValue as? CGSize {
                move.fromValue = CGSize(width: from.width, height: from.height * scale)
            } else if let from = move.fromValue as? CGPoint {
                move.fromValue = CGPoint(x: from.x, y: from.y * scale)
            }
            add(move, forKey: key)
        }
    }
}
