// The scene's name, which the app switcher and Stage Manager show
// (docs/ios/port/11-screens-home-checkin.md §2.3; `hooks/useDocumentTitle.js`):
// the page's title, or, where that doesn't say where you are, the words the
// page names itself with ("Evening check-in summary"). The web's tab adds the
// app's name, which the system says itself here.

import SwiftUI

private struct SceneTitleView: UIViewRepresentable {
    let title: String
    /// Whether the page is the one showing. A page under a flow, and an iPad's
    /// place behind another, stay in the window.
    let isInFront: Bool

    final class Probe: UIView {
        var title = "" { didSet { apply() } }
        var isInFront = true { didSet { apply() } }

        /// Coming back to a page puts its view back in the window.
        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }

        private func apply() {
            guard isInFront, let scene = window?.windowScene, scene.title != title else { return }
            scene.title = title
        }
    }

    func makeUIView(context: Context) -> Probe {
        let view = Probe()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: Probe, context: Context) {
        if view.isInFront != isInFront { view.isInFront = isInFront }
        if view.title != title { view.title = title }
    }
}

private struct SceneTitle: ViewModifier {
    let title: String
    @Environment(AppRouter.self) private var router: AppRouter?
    @Environment(\.place) private var place
    @Environment(\.isInFlow) private var isInFlow

    func body(content: Content) -> some View {
        content.background(SceneTitleView(title: title, isInFront: router?.isInFront(place: place, isInFlow: isInFlow) != false))
    }
}

extension View {
    /// Names the scene while this page is up.
    func sceneTitle(_ title: String) -> some View { modifier(SceneTitle(title: title)) }
}
