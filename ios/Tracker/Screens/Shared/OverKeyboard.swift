// What has to stay in sight while something is typed on a page. A number pad has
// no Return, so the button that sends what is typed must be over the keys. The
// system sees only to the words, and leaves the foot of their box under them.
// And what was filled in, when that brings a bar up over it.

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

    /// Brings this back into sight when `words` are said in it, unless the
    /// person had scrolled away from it.
    func keptInSight(saying words: String?) -> some View { modifier(KeptInSight(words: words)) }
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
                guard typing.isTyping, let scroller else { return }
                // Once the keys are up, and the system has moved the page its way.
                try? await Task.sleep(for: .milliseconds(450))
                if !Task.isCancelled { withAnimation(Motion.quick.unless(reduceMotion)) { scroller.scrollTo(name) } }
            }
    }
}

private struct KeptInSight: ViewModifier {
    let words: String?
    @State private var isSeen = false
    @Namespace private var name
    @Environment(\.pageScroller) private var scroller
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .id(name)
            .onScrollVisibilityChange(threshold: 0.1) { isSeen = $0 }
            .onChange(of: words) {
                guard words != nil, isSeen, let scroller else { return }
                Task {
                    // Once the words are laid out and the bar is up.
                    try? await Task.sleep(for: .milliseconds(100))
                    withAnimation(Motion.quick.unless(reduceMotion)) { scroller.scrollTo(name) }
                }
            }
    }
}
