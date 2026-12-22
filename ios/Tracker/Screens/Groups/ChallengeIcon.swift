// A challenge's mark (docs/ios/port/13-screens-social-you.md §6.9;
// `src/screens/groups/ChallengeIcon.jsx`): a trophy for a race, the counted
// tracker's own glyph for a streak. `ChallengeRowReading.glyph` picks it, so
// that a streak wears the same one everywhere.
//
//     RowIcon(icon: ConceptIcon(ChallengeRowReading.glyph(v, tracker: tracker)), color: .brick)
//     ChallengeIcon(challenge, tracker: tracker, size: 24)

import SwiftUI
import TrackerKit

/// The mark on its own. The row or the heading beside it says the name.
struct ChallengeIcon: View {
    private let glyph: GlyphName
    private let size: CGFloat
    private let relativeTo: Font.TextStyle

    /// - Parameter tracker: The one you count it with, wherever you have one.
    init(_ value: ChallengeValue?, tracker: TrackerRef? = nil, size: CGFloat = 20, relativeTo: Font.TextStyle = .body) {
        glyph = ChallengeRowReading.glyph(value, tracker: tracker)
        self.size = size
        self.relativeTo = relativeTo
    }

    var body: some View {
        ConceptIconView(ConceptIcon(glyph), size: size, relativeTo: relativeTo).accessibilityHidden(true)
    }
}
