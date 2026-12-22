// The scene's name, which the app switcher and Stage Manager show
// (docs/ios/port/11-screens-home-checkin.md §2.3; `hooks/useDocumentTitle.js`):
// the page's title, or, where that doesn't say where you are, the words the
// page names itself with ("Evening check-in summary"). The web's tab adds the
// app's name, which the system says itself here.

import SwiftUI

private struct SceneTitleView: UIViewRepresentable {
    let title: String

    final class Probe: UIView {
        var title = "" { didSet { apply() } }

        /// Coming back to a page puts its view back in the window.
        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }

        private func apply() {
            guard let scene = window?.windowScene, scene.title != title else { return }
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
        view.title = title
    }
}

extension View {
    /// Names the scene while this page is up.
    func sceneTitle(_ title: String) -> some View { background(SceneTitleView(title: title)) }
}
