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

    func body(content: Content) -> some View {
        content
            // What the page moves to is a line under this, so that it stands
            // clear of the keys, which are drawn some 12 points higher than the
            // system says. (Padding round the id is left out of the move.)
            .background(alignment: .bottom) {
                Color.clear.frame(height: 1).alignmentGuide(.bottom) { $0[.bottom] - Space.s6 }.id(name)
            }
            .task(id: typing) {
                guard typing.isTyping, let scroller else { return }
                // Once the keys are up, and the system has moved the page its way.
                try? await Task.sleep(for: .milliseconds(450))
                if !Task.isCancelled { withAnimation(Motion.quick) { scroller.scrollTo(name) } }
            }
    }
}
