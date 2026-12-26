// An iPad's window with no room for the sidebar at the largest text. The system
// calls a window from about 580 points wide a regular one, and there the
// sidebar leaves a page as wide as two words are long: "Trackers" broke before
// its last letter. Such a window is told it is a narrow one, so the bar of tabs,
// the pages and the sheets are what a narrow window has.

import SwiftUI
import UIKit

extension View {
    /// On what fills a window, the app's own and the toasts'.
    func narrowsWindowForLargeText() -> some View { background { LargeTextWindow().accessibilityHidden(true) } }
}

struct LargeTextWindow: UIViewRepresentable {
    /// Beside the sidebar a page keeps this much, a narrow window's own.
    private static let leastPage: CGFloat = 400

    static func isNarrow(width: CGFloat, text: UIContentSizeCategory) -> Bool {
        text.isAccessibilityCategory && width < AppShell.sidebarWidth(largeText: true) + leastPage
    }

    func makeUIView(context: Context) -> Anchor { Anchor() }
    func updateUIView(_ anchor: Anchor, context: Context) {}

    final class Anchor: UIView {
        private var hasNarrowed = false
        /// What the window was told before, if anything.
        private var before: UIUserInterfaceSizeClass?

        init() {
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
            guard isNarrow != hasNarrowed else { return }
            hasNarrowed = isNarrow
            if isNarrow {
                before = window.traitOverrides.contains(UITraitHorizontalSizeClass.self) ? window.traitOverrides.horizontalSizeClass : nil
                window.traitOverrides.horizontalSizeClass = .compact
                ScratchGauge.log("\(ObjectIdentifier(self).hashValue % 10007) narrows \(ObjectIdentifier(window).hashValue % 10007), before: \(before.map { "\($0.rawValue)" } ?? "none")")
            } else if let before {
                ScratchGauge.log("\(ObjectIdentifier(self).hashValue % 10007) puts back \(before.rawValue)")
                window.traitOverrides.horizontalSizeClass = before
            } else {
                ScratchGauge.log("\(ObjectIdentifier(self).hashValue % 10007) lets go")
                window.traitOverrides.remove(UITraitHorizontalSizeClass.self)
            }
        }
    }
}
