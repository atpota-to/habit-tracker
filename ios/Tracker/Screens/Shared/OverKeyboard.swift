// What has to stay in sight while something is typed on a page. A number pad has
// no Return, so the button that sends what is typed must be over the keys; the
// system only sees to the field, and leaves the foot of that under them.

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

    /// The keys are drawn 12 points or so higher than the system says, and this
    /// stands 12 over them.
    private static let room = Space.s6

    func body(content: Content) -> some View {
        content
            // Its room is in what the page moves to, and not in the layout.
            .padding(.bottom, Self.room).id(name).padding(.bottom, -Self.room)
            .task(id: typing) {
                guard typing.isTyping, let scroller else { return }
                // Once the keys are up, and the system has moved the page its way.
                try? await Task.sleep(for: .milliseconds(450))
                if !Task.isCancelled { withAnimation(Motion.quick) { scroller.scrollTo(name) } }
            }
    }
}
