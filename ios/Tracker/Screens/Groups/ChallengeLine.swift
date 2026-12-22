// A challenge row's line under its name (docs/ios/port/13-screens-social-you.md
// §6.9; `src/screens/groups/ChallengeLine.jsx`): "Most km in October · 13 days
// left". A rule too long for one line wraps, and the time left stays whole on
// whichever line it lands. It reads as `Groups.rowLine`'s words.

import SwiftUI
import TrackerKit

struct ChallengeLine: View {
    let line: Groups.RowLine
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        Text(verbatim: Self.drawn(line, breaks: textSize.isAccessibilitySize)).accessibilityLabel(Text(verbatim: line.words))
    }

    /// - Parameter breaks: At the largest text sizes the time takes the line
    ///   breaks it needs.
    nonisolated static func drawn(_ line: Groups.RowLine, breaks: Bool) -> String {
        guard !breaks, !line.when.isEmpty else { return line.words }
        return line.rule + (line.rule.isEmpty ? "" : " · ") + line.when.replacingOccurrences(of: " ", with: "\u{A0}")
    }
}
