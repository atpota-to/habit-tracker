// A heading for VoiceOver alone, over what the page already says to the eye:
// the tab that is on names what is under it (`<h2 className="sr">`;
// docs/ios/port/13-screens-social-you.md §2.10, §5.5).

import SwiftUI

/// It takes no height, so its top is the list's own, and it says that it comes
/// first: it goes in a container with what it heads.
struct HiddenHeading: View {
    private let words: String

    init(_ words: String) { self.words = words }

    var body: some View {
        Color.clear.frame(height: 0).accessibilityElement().accessibilityLabel(Text(verbatim: words)).heading(2)
            .accessibilitySortPriority(1)
    }
}
