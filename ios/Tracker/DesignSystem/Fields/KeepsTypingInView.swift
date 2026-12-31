// What is being typed stays in view in a sheet (docs/ios/port/
// 10-design-system.md §9.7).

import SwiftUI

extension View {
    /// On a sheet's scroll view. The keyboard makes the sheet shorter instead
    /// of covering it, so the scroll view never learns that the field being
    /// typed in went under the foot.
    func keepsTypingInView() -> some View { modifier(KeepsTypingInView()) }

    /// What is wrong with the field being typed in, said under it: that has to
    /// show too, where a press refused leaves the keyboard up.
    func staysInViewUnderTyping(_ isWrong: Bool) -> some View { modifier(UnderTyping(isWrong: isWrong)) }
}

/// How far what is said under the field being typed in goes on below it.
private nonisolated struct UnderTypingHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct UnderTyping: ViewModifier {
    let isWrong: Bool
    @State private var height: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .preference(key: UnderTypingHeight.self, value: isWrong ? height : 0)
    }
}

private struct KeepsTypingInView: ViewModifier {
    private struct Moment: Hashable {
        var height: CGFloat = 0
        var keys = 0
        /// `UnderTypingHeight`.
        var under: CGFloat = 0
    }

    @State private var moment = Moment()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: CGFloat.self) { $0.visibleRect.height } action: { moment.height = $1 }
            .onPreferenceChange(UnderTypingHeight.self) { moment.under = $0 }
            .onReceive(Self.posted(UITextField.textDidBeginEditingNotification)) { _ in moment.keys += 1 }
            .onReceive(Self.posted(UITextView.textDidBeginEditingNotification)) { _ in moment.keys += 1 }
            .onReceive(Self.posted(UITextView.textDidChangeNotification)) { _ in moment.keys += 1 }
            .onReceive(Self.posted(UIResponder.keyboardWillShowNotification)) { _ in FirstResponder.meetKeyboard(animated: !reduceMotion) }
            .task(id: moment) {
                // Once the sheet has its new height.
                guard (try? await Task.sleep(for: .milliseconds(60))) != nil else { return }
                FirstResponder.scrollIntoView(under: moment.under, animated: !reduceMotion)
            }
    }

    private static func posted(_ name: Notification.Name) -> NotificationCenter.Publisher {
        NotificationCenter.default.publisher(for: name)
    }
}

extension FirstResponder {
    /// From a keyboard's coming to the sheet's height over it.
    private static var isMeeting = false

    /// Has the scroll view typing goes on in close with the foot over a keyboard
    /// that comes, and the field stay in view in it.
    ///
    /// The system lays a sheet out twice for one (`SheetRoom`), and posts this
    /// between the two, inside the keyboard's animation. In the first the
    /// scroll view runs on under the keyboard; in the second it ends over it,
    /// and what the first set going would start as much too short, a short one
    /// from less than nothing.
    fileprivate static func meetKeyboard(animated: Bool) {
        guard DeviceTraits.isPhone, !isMeeting, let field = now as? UIView & UITextInput, let scroll = scrollView(around: field) else { return }
        let covered = scroll.adjustedContentInset.bottom, motion = scroll.layer.starting("bounds.size").first
        guard covered > 0 || motion != nil else { return }

        // It, the views SwiftUI clips it with, and the fade at its edges.
        let grown = scroll.layer.startingSize + covered
        var views: [UIView] = [scroll]
        while let next = views.last?.superview, next.bounds.size == scroll.bounds.size { views.append(next) }
        for view in views { view.layer.start(motion, tallerBy: grown) }
        let fade = [views.last, views.last?.superview].flatMap { $0?.layer.mask?.sublayers ?? [] }
        if let middle = fade.max(by: { $0.bounds.height < $1.bounds.height }) {
            middle.start(motion, tallerBy: grown)
            for foot in fade where foot.frame.minY > middle.frame.minY { foot.start(motion, lowerBy: grown) }
        }

        // Scrolled now, SwiftUI would put it back in the second.
        isMeeting = true
        DispatchQueue.main.async {
            isMeeting = false
            let height = scroll.bounds.height
            let part = scroll.convert(part(of: field, in: height), from: field), stood = scroll.contentOffset.y
            let y = max(0, min(max(stood, part.maxY - height), part.minY, scroll.contentSize.height - height))
            scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: y), animated: false)
            if animated { scroll.layer.add(motion, along: "bounds.origin", from: CGPoint(x: 0, y: stood - y), to: CGPoint.zero) }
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

    /// Scrolls to what has to show of the field typing goes to, and of what is
    /// said `under` it, no further.
    fileprivate static func scrollIntoView(under: CGFloat, animated: Bool) {
        guard !isMeeting, let field = now as? UIView & UITextInput else { return }
        var parent = field.superview
        while let view = parent {
            if let scroll = view as? UIScrollView {
                var part = scroll.convert(part(of: field, in: scroll.bounds.height), from: field)
                if part.height + under <= scroll.bounds.height { part.size.height += under }
                scroll.scrollRectToVisible(part, animated: animated)
            }
            parent = view.superview
        }
    }
}

private extension CALayer {
    /// What a layout has just set going, none of it on the screen yet.
    func starting(_ keyPath: String) -> [CABasicAnimation] {
        (animationKeys() ?? []).compactMap { animation(forKey: $0) as? CABasicAnimation }
            .filter { $0.keyPath == keyPath && $0.isAdditive && $0.beginTime == 0 }
    }

    /// How much taller than it is it starts.
    var startingSize: CGFloat { starting("bounds.size").reduce(0) { $0 + (($1.fromValue as? CGSize)?.height ?? 0) } }

    /// Has it start this much taller than it ends, from the same top.
    func start(_ motion: CABasicAnimation?, tallerBy height: CGFloat) {
        add(motion, along: "bounds.size", from: CGSize(width: 0, height: height - startingSize), to: CGSize.zero)
        start(motion, lowerBy: height * anchorPoint.y)
    }

    func start(_ motion: CABasicAnimation?, lowerBy height: CGFloat) {
        let lower = starting("position").reduce(0) { $0 + (($1.fromValue as? CGPoint)?.y ?? 0) }
        add(motion, along: "position", from: CGPoint(x: 0, y: height - lower), to: CGPoint.zero)
    }

    /// Adds one that goes as `motion` does to what is going on.
    func add(_ motion: CABasicAnimation?, along keyPath: String, from: Any, to: Any) {
        guard let motion = motion?.copy() as? CABasicAnimation else { return }
        motion.keyPath = keyPath
        motion.fromValue = from
        motion.toValue = to
        // With no key, since a second keyboard's would take its place.
        add(motion, forKey: nil)
    }
}
