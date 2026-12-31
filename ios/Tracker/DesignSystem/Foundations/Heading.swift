// A primitive's `headingLevel` (docs/ios/port/10-design-system.md §9).

import SwiftUI

extension View {
    /// Makes words a heading to VoiceOver, at the web's level: 1 for a page's
    /// title, 2 for a section's, 3 for one inside it.
    func heading(_ level: Int) -> some View {
        accessibilityAddTraits(.isHeader).accessibilityHeading(.init(level))
    }
}

extension AccessibilityHeadingLevel {
    nonisolated fileprivate init(_ level: Int) {
        self = switch level {
        case 1: .h1
        case 2: .h2
        case 3: .h3
        case 4: .h4
        case 5: .h5
        case 6: .h6
        default: .unspecified
        }
    }
}
