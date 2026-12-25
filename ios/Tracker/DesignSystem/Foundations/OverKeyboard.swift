// What has to stay in sight while something is typed on a page. A number pad has
// no Return, so the button that sends what is typed must be over the keys. The
// system sees only to the words, and leaves the foot of their box under them.

import SwiftUI

extension EnvironmentValues {
    /// Moves the page to a view inside it, by the view's id; nil off a page.
    @Entry var pageScroller: ScrollViewProxy? = nil
}

extension View {
    /// Brings this up over the keyboard once that is there, and again when
    /// `place` changes: a round added moves its form down.
    func keptOverKeyboard(while isTyping: Bool, at place: AnyHashable? = nil) -> some View {
        modifier(OverKeyboard(typing: .init(isTyping: isTyping, place: place)))
    }
}

private struct OverKeyboard: ViewModifier {
    struct Typing: Equatable {
        var isTyping: Bool
        var place: AnyHashable?
    }

    let typing: Typing
    @Namespace private var name
    @Environment(\.pageScroller) private var scroller
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .id(name)
            .task(id: typing) {
                // Once the system has moved the page its way.
                try? await Task.sleep(for: .milliseconds(450))
                if !Task.isCancelled { bringUp() }
            }
            // And once the keys are up, however long they took.
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in bringUp() }
    }

    private func bringUp() {
        guard typing.isTyping, let scroller else { return }
        withAnimation(Motion.quick.unless(reduceMotion)) { scroller.scrollTo(name) }
    }
}
