// The last note of a journal, on its tile (docs/ios/port/10-design-system.md
// §9.9; the web's `TileQuote` in `Tile.jsx`). Artboards DD3 "Garden log", D15.

import SwiftUI
import TrackerKit

/// The note in quotes, three lines at most, and when it was written.
struct TileQuote: View {
    private let text: String
    private let when: String?
    @Environment(\.trackerLabel) private var label

    init(text: String, when: String?) {
        self.text = text
        self.when = when
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: quoted).type(.secondary).lineLimit(3).foregroundStyle(label.palette.inkDeep)
            if let when, !when.isEmpty {
                Text(verbatim: when).type(.micro).foregroundStyle(label.palette.ink)
            }
        }
        .spokenElement([quoted, when].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " "))
    }

    private var quoted: String { "“\(text)”" }
}

#Preview("TileQuote") {
    TileQuote(text: "Garlic in, bed three. Mulched with the last of the straw.", when: "Thursday")
        .padding().background(TrackerLabel.mustard.palette.tint, in: .rounded(Radius.card))
        .trackerLabel(.mustard)
        .frame(width: 200)
}
