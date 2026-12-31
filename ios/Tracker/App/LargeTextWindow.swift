// An iPad's window with no room for the sidebar at the largest text. The system
// calls a window from about 580 points wide a regular one, and there the
// sidebar leaves a page as wide as two words are long: "Trackers" broke before
// its last letter. Such a window is told it is a narrow one, so the bar of tabs,
// the pages and the sheets are what a narrow window has.

import SwiftUI
import UIKit

extension View {
    /// On what fills a window, the app's own and the toasts'.
    func narrowsWindowForLargeText() -> some View { modifier(NarrowsForLargeText()) }
}

private struct NarrowsForLargeText: ViewModifier {
    @State private var told = LargeTextWindow.Told()

    func body(content: Content) -> some View { content.background { LargeTextWindow(told: told).accessibilityHidden(true) } }
}

struct LargeTextWindow: UIViewRepresentable {
    /// What the window has been told. The anchor can't keep it: SwiftUI makes
    /// that again as the first screens change, and the next one would take the
    /// last one's word for the window's own, and never let go of it.
    @MainActor final class Told {
        fileprivate var isNarrow = false
        /// What the window was told before, if anything.
        fileprivate var before: UIUserInterfaceSizeClass?
    }

    let told: Told

    /// Beside the sidebar a page keeps this much, a narrow window's own.
    private static let leastPage: CGFloat = 400

    static func isNarrow(width: CGFloat, text: UIContentSizeCategory) -> Bool {
        text.isAccessibilityCategory && width < AppShell.sidebarWidth(largeText: true) + leastPage
    }

    func makeUIView(context: Context) -> Anchor { Anchor(told) }
    func updateUIView(_ anchor: Anchor, context: Context) {}

    final class Anchor: UIView {
        private let told: Told

        init(_ told: Told) {
            self.told = told
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (self: Self, _) in self.look() }
        }

        @available(*, unavailable) required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            look()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            look()
        }

        private func look() {
            guard let window else { return }
            let isNarrow = LargeTextWindow.isNarrow(width: window.bounds.width, text: traitCollection.preferredContentSizeCategory)
            guard isNarrow != told.isNarrow else { return }
            told.isNarrow = isNarrow
            if isNarrow {
                told.before = window.traitOverrides.contains(UITraitHorizontalSizeClass.self) ? window.traitOverrides.horizontalSizeClass : nil
                window.traitOverrides.horizontalSizeClass = .compact
            } else if let before = told.before {
                window.traitOverrides.horizontalSizeClass = before
            } else {
                window.traitOverrides.remove(UITraitHorizontalSizeClass.self)
            }
        }
    }
}
