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

    /// The same for a field on a page with a foot, whose words push the foot up
    /// as it takes the keyboard: with its own error, clear of the fade.
    func keptOverFoot(while isTyping: Bool, saying error: String?) -> some View {
        background { Color.clear.keptOverKeyboard(while: isTyping, at: error).padding(.bottom, -Size.fadeFoot) }
    }

    /// Brings this into sight when `words` are said in it, clear of a bar that
    /// came up with them, unless the person has scrolled since they asked.
    func keptInSight(while isAsking: Bool, saying words: String?) -> some View {
        modifier(KeptInSight(isAsking: isAsking, words: words))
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

private struct KeptInSight: ViewModifier {
    /// Where it is on the screen. Not observed: it changes with every scroll.
    private final class Place {
        var now: CGFloat = 0
        /// Where it was once asked, nil until the page has settled from that.
        var asked: CGFloat?
    }

    let isAsking: Bool
    let words: String?
    @State private var place = Place()
    @Namespace private var name
    @Environment(\.pageScroller) private var scroller
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            // With room for the fade over a bar.
            .background { Color.clear.id(name).padding(.bottom, -Size.fadeFoot) }
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { place.now = $0 }
            .task(id: isAsking) {
                guard isAsking else { return }
                place.asked = nil
                try? await Task.sleep(for: Self.settling)
                if !Task.isCancelled { place.asked = place.now }
            }
            .onChange(of: words) {
                guard words != nil, let scroller, abs((place.asked ?? place.now) - place.now) < 8 else { return }
                Task {
                    try? await Task.sleep(for: Self.settling)
                    withAnimation(Motion.quick.unless(reduceMotion)) { scroller.scrollTo(name) }
                }
            }
    }

    /// Until the words are laid out and the bar is up.
    private static let settling = Duration.milliseconds(100)
}
